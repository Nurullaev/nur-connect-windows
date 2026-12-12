// The IPv6 listener table needs winsock2.h, which has to come before the
// windows.h that proxy_plugin.h pulls in.
#include <winsock2.h>
#include <ws2ipdef.h>

#include "proxy_plugin.h"

// This must be included before many other Windows headers.
#include <windows.h>

#include <WinInet.h>
#include <Ras.h>
#include <RasError.h>
#include <iphlpapi.h>
#include <stdlib.h>
#include <algorithm>
#include <functional>
#include <map>
#include <optional>
#include <string>
#include <vector>

#pragma comment(lib, "wininet")
#pragma comment(lib, "Rasapi32")
#pragma comment(lib, "iphlpapi")

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <memory>

namespace
{

constexpr int kMinProxyPort = 1;
constexpr int kMaxProxyPort = 65535;
constexpr wchar_t kProxyServerPrefix[] = L"127.0.0.1:";

std::wstring Utf8ToWide(const std::string& value)
{
  if (value.empty())
  {
    return {};
  }
  const int size = MultiByteToWideChar(
      CP_UTF8, 0, value.c_str(), static_cast<int>(value.size()), nullptr, 0);
  if (size <= 0)
  {
    return std::wstring(value.begin(), value.end());
  }
  std::wstring result(size, L'\0');
  MultiByteToWideChar(
      CP_UTF8, 0, value.c_str(), static_cast<int>(value.size()),
      result.data(), size);
  return result;
}

std::wstring BuildBypassList(const flutter::EncodableList& bypassDomain)
{
  std::wstring bypassList;
  for (const auto& domain : bypassDomain)
  {
    const auto& value = std::get<std::string>(domain);
    if (!bypassList.empty())
    {
      bypassList += L";";
    }
    bypassList += Utf8ToWide(value);
  }
  return bypassList;
}

bool IsStringList(const flutter::EncodableList& values)
{
  return std::all_of(
      values.begin(), values.end(), [](const auto& value)
      {
        return std::holds_alternative<std::string>(value);
      });
}

bool SetOptionsForConnection(
    INTERNET_PER_CONN_OPTION_LIST& list,
    LPTSTR connection)
{
  list.pszConnection = connection;
  return InternetSetOption(
      nullptr,
      INTERNET_OPTION_PER_CONNECTION_OPTION,
      &list,
      sizeof(list)) != FALSE;
}

bool ForEachConnection(const std::function<bool(LPTSTR)>& visit)
{
  bool success = visit(nullptr);

  DWORD size = 0;
  DWORD count = 0;
  auto ret = RasEnumEntries(nullptr, nullptr, nullptr, &size, &count);
  if (ret == ERROR_BUFFER_TOO_SMALL && count > 0)
  {
    std::vector<RASENTRYNAME> entries(count);
    for (auto& entry : entries)
    {
      entry.dwSize = sizeof(RASENTRYNAME);
    }
    ret = RasEnumEntries(nullptr, nullptr, entries.data(), &size, &count);
    if (ret == ERROR_SUCCESS)
    {
      for (DWORD i = 0; i < count; i++)
      {
        success = visit(entries[i].szEntryName) && success;
      }
    }
    else
    {
      success = false;
    }
  }
  else if (ret != ERROR_SUCCESS)
  {
    success = false;
  }

  return success;
}

bool ApplyOptionsToConnections(INTERNET_PER_CONN_OPTION_LIST& list)
{
  return ForEachConnection([&list](LPTSTR connection)
  {
    return SetOptionsForConnection(list, connection);
  });
}

bool NotifySettingsChanged()
{
  const bool changed = InternetSetOption(
      nullptr, INTERNET_OPTION_SETTINGS_CHANGED, nullptr, 0) != FALSE;
  const bool refreshed = InternetSetOption(
      nullptr, INTERNET_OPTION_REFRESH, nullptr, 0) != FALSE;
  return changed && refreshed;
}

// What a connection had before the first start, kept under the app's own
// key so a crash or a reboot in between does not lose it.
constexpr wchar_t kBackupKey[] = L"Software\\Nur Connect\\ProxyBackup";

struct ProxySettings
{
  DWORD flags = PROXY_TYPE_DIRECT;
  std::wstring server;
  std::wstring bypass;
  std::wstring autoConfigUrl;
};

std::wstring ConnectionName(LPTSTR connection)
{
  return connection == nullptr ? L"(default)" : std::wstring(connection);
}

std::wstring TakeString(LPWSTR value)
{
  if (value == nullptr)
  {
    return {};
  }
  std::wstring result = value;
  GlobalFree(value);
  return result;
}

std::optional<ProxySettings> QuerySettings(LPTSTR connection)
{
  std::vector<INTERNET_PER_CONN_OPTION> options(4);
  options[0].dwOption = INTERNET_PER_CONN_FLAGS;
  options[1].dwOption = INTERNET_PER_CONN_PROXY_SERVER;
  options[2].dwOption = INTERNET_PER_CONN_PROXY_BYPASS;
  options[3].dwOption = INTERNET_PER_CONN_AUTOCONFIG_URL;

  INTERNET_PER_CONN_OPTION_LIST list = {};
  list.dwSize = sizeof(list);
  list.pszConnection = connection;
  list.dwOptionCount = static_cast<DWORD>(options.size());
  list.pOptions = options.data();
  DWORD size = sizeof(list);
  if (InternetQueryOption(
          nullptr, INTERNET_OPTION_PER_CONNECTION_OPTION, &list, &size) ==
      FALSE)
  {
    return std::nullopt;
  }
  ProxySettings settings;
  settings.flags = options[0].Value.dwValue;
  settings.server = TakeString(options[1].Value.pszValue);
  settings.bypass = TakeString(options[2].Value.pszValue);
  settings.autoConfigUrl = TakeString(options[3].Value.pszValue);
  return settings;
}

bool WriteSettings(LPTSTR connection, ProxySettings settings)
{
  std::vector<INTERNET_PER_CONN_OPTION> options(4);
  options[0].dwOption = INTERNET_PER_CONN_FLAGS;
  options[0].Value.dwValue = settings.flags;
  options[1].dwOption = INTERNET_PER_CONN_PROXY_SERVER;
  options[1].Value.pszValue = settings.server.data();
  options[2].dwOption = INTERNET_PER_CONN_PROXY_BYPASS;
  options[2].Value.pszValue = settings.bypass.data();
  options[3].dwOption = INTERNET_PER_CONN_AUTOCONFIG_URL;
  options[3].Value.pszValue = settings.autoConfigUrl.data();

  INTERNET_PER_CONN_OPTION_LIST list = {};
  list.dwSize = sizeof(list);
  list.dwOptionCount = static_cast<DWORD>(options.size());
  list.pOptions = options.data();
  return SetOptionsForConnection(list, connection);
}

std::wstring BackupKeyOf(LPTSTR connection)
{
  return std::wstring(kBackupKey) + L"\\" + ConnectionName(connection);
}

std::optional<std::wstring> ReadBackupString(HKEY key, const wchar_t* name)
{
  DWORD size = 0;
  if (RegGetValueW(key, nullptr, name, RRF_RT_REG_SZ, nullptr, nullptr, &size) !=
      ERROR_SUCCESS)
  {
    return std::nullopt;
  }
  std::wstring value(size / sizeof(wchar_t), L'\0');
  if (RegGetValueW(
          key, nullptr, name, RRF_RT_REG_SZ, nullptr, value.data(), &size) !=
      ERROR_SUCCESS)
  {
    return std::nullopt;
  }
  value.resize(wcsnlen(value.c_str(), value.size()));
  return value;
}

std::optional<ProxySettings> ReadBackup(LPTSTR connection)
{
  HKEY key = nullptr;
  if (RegOpenKeyExW(
          HKEY_CURRENT_USER, BackupKeyOf(connection).c_str(), 0, KEY_READ,
          &key) != ERROR_SUCCESS)
  {
    return std::nullopt;
  }
  ProxySettings settings;
  DWORD flags = 0;
  DWORD size = sizeof(flags);
  const bool hasFlags =
      RegGetValueW(
          key, nullptr, L"Flags", RRF_RT_REG_DWORD, nullptr, &flags, &size) ==
      ERROR_SUCCESS;
  const auto server = ReadBackupString(key, L"Server");
  const auto bypass = ReadBackupString(key, L"Bypass");
  const auto autoConfigUrl = ReadBackupString(key, L"AutoConfigUrl");
  RegCloseKey(key);
  if (!hasFlags || !server || !bypass || !autoConfigUrl)
  {
    return std::nullopt;
  }
  settings.flags = flags;
  settings.server = *server;
  settings.bypass = *bypass;
  settings.autoConfigUrl = *autoConfigUrl;
  return settings;
}

bool HasBackup(LPTSTR connection)
{
  HKEY key = nullptr;
  if (RegOpenKeyExW(
          HKEY_CURRENT_USER, BackupKeyOf(connection).c_str(), 0, KEY_READ,
          &key) != ERROR_SUCCESS)
  {
    return false;
  }
  RegCloseKey(key);
  return true;
}

void SaveBackup(LPTSTR connection, const ProxySettings& settings)
{
  HKEY key = nullptr;
  if (RegCreateKeyExW(
          HKEY_CURRENT_USER, BackupKeyOf(connection).c_str(), 0, nullptr, 0,
          KEY_WRITE, nullptr, &key, nullptr) != ERROR_SUCCESS)
  {
    return;
  }
  auto setString = [key](const wchar_t* name, const std::wstring& value)
  {
    RegSetValueExW(
        key, name, 0, REG_SZ, reinterpret_cast<const BYTE*>(value.c_str()),
        static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
  };
  RegSetValueExW(
      key, L"Flags", 0, REG_DWORD, reinterpret_cast<const BYTE*>(&settings.flags),
      sizeof(settings.flags));
  setString(L"Server", settings.server);
  setString(L"Bypass", settings.bypass);
  setString(L"AutoConfigUrl", settings.autoConfigUrl);
  RegCloseKey(key);
}

// Removes [path] only while it holds neither subkeys nor values.
void DeleteKeyIfEmpty(const wchar_t* path)
{
  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, path, 0, KEY_READ, &key) !=
      ERROR_SUCCESS)
  {
    return;
  }
  DWORD subkeys = 0;
  DWORD values = 0;
  const bool read =
      RegQueryInfoKeyW(
          key, nullptr, nullptr, nullptr, &subkeys, nullptr, nullptr, &values,
          nullptr, nullptr, nullptr, nullptr) == ERROR_SUCCESS;
  RegCloseKey(key);
  if (read && subkeys == 0 && values == 0)
  {
    RegDeleteKeyW(HKEY_CURRENT_USER, path);
  }
}

void DropBackup(LPTSTR connection)
{
  RegDeleteTreeW(HKEY_CURRENT_USER, BackupKeyOf(connection).c_str());
  // Once no connection has a copy left, leave no empty keys behind.
  DeleteKeyIfEmpty(kBackupKey);
  DeleteKeyIfEmpty(L"Software\\Nur Connect");
}

bool IsOurs(const ProxySettings& settings);

// The first start keeps what the connection had; a later start, or one
// after a crash left our own address in place, has nothing new to keep.
void KeepOriginal(LPTSTR connection)
{
  if (HasBackup(connection))
  {
    return;
  }
  const auto current = QuerySettings(connection);
  if (current && !IsOurs(*current))
  {
    SaveBackup(connection, *current);
  }
}

// Puts back what the connection had before our first start, but only while
// it still points at us: a proxy the user set in between stays theirs.
bool RestoreConnection(LPTSTR connection)
{
  const auto current = QuerySettings(connection);
  if (!current)
  {
    return false;
  }
  if (!IsOurs(*current))
  {
    DropBackup(connection);
    return true;
  }
  auto original = ReadBackup(connection);
  ProxySettings next;
  if (original)
  {
    next = *original;
  }
  else
  {
    // Nothing kept, as after an older version: leave no trace of ours.
    next.flags = (current->flags & ~PROXY_TYPE_PROXY) | PROXY_TYPE_DIRECT;
    next.autoConfigUrl = current->autoConfigUrl;
  }
  const bool written = WriteSettings(connection, next);
  if (written)
  {
    DropBackup(connection);
  }
  return written;
}

bool startProxy(const int port, const flutter::EncodableList& bypassDomain)
{
  ForEachConnection([](LPTSTR connection)
  {
    KeepOriginal(connection);
    return true;
  });

  auto url = kProxyServerPrefix + std::to_wstring(port);
  auto bypassList = BuildBypassList(bypassDomain);
  std::vector<INTERNET_PER_CONN_OPTION> options(3);

  INTERNET_PER_CONN_OPTION_LIST list = {};
  list.dwSize = sizeof(list);
  list.dwOptionCount = static_cast<DWORD>(options.size());
  list.pOptions = options.data();

  options[0].dwOption = INTERNET_PER_CONN_FLAGS;
  options[0].Value.dwValue = PROXY_TYPE_DIRECT | PROXY_TYPE_PROXY;

  options[1].dwOption = INTERNET_PER_CONN_PROXY_SERVER;
  options[1].Value.pszValue = url.data();

  options[2].dwOption = INTERNET_PER_CONN_PROXY_BYPASS;
  options[2].Value.pszValue = bypassList.data();

  const bool optionsApplied = ApplyOptionsToConnections(list);
  const bool settingsNotified = NotifySettingsChanged();
  return optionsApplied && settingsNotified;
}

bool stopProxy()
{
  const bool restored = ForEachConnection(RestoreConnection);
  const bool settingsNotified = NotifySettingsChanged();
  return restored && settingsNotified;
}

std::optional<int> ProxyPort(const std::wstring& server)
{
  const std::wstring prefix = kProxyServerPrefix;
  if (server.size() <= prefix.size() || server.size() > prefix.size() + 5 ||
      server.compare(0, prefix.size(), prefix) != 0)
  {
    return std::nullopt;
  }
  int port = 0;
  for (size_t i = prefix.size(); i < server.size(); i++)
  {
    if (server[i] < L'0' || server[i] > L'9')
    {
      return std::nullopt;
    }
    port = port * 10 + (server[i] - L'0');
  }
  if (port < kMinProxyPort || port > kMaxProxyPort)
  {
    return std::nullopt;
  }
  return port;
}

bool IsOurs(const ProxySettings& settings)
{
  return (settings.flags & PROXY_TYPE_PROXY) != 0 &&
         ProxyPort(settings.server).has_value();
}

template <typename Table>
bool TableHasPort(const std::vector<BYTE>& buffer, int port)
{
  const auto* table = reinterpret_cast<const Table*>(buffer.data());
  for (DWORD i = 0; i < table->dwNumEntries; i++)
  {
    const auto localPort =
        _byteswap_ushort(static_cast<USHORT>(table->table[i].dwLocalPort));
    if (localPort == port)
    {
      return true;
    }
  }
  return false;
}

std::optional<bool> HasTcpListener(ULONG family, int port)
{
  std::vector<BYTE> buffer;
  DWORD size = 0;
  DWORD result = ERROR_INSUFFICIENT_BUFFER;
  for (int attempt = 0; attempt < 3 && result == ERROR_INSUFFICIENT_BUFFER;
       attempt++)
  {
    buffer.resize(size);
    result = GetExtendedTcpTable(
        buffer.empty() ? nullptr : buffer.data(), &size, FALSE, family,
        TCP_TABLE_OWNER_PID_LISTENER, 0);
  }
  if (result != NO_ERROR)
  {
    return std::nullopt;
  }
  return family == AF_INET
             ? TableHasPort<MIB_TCPTABLE_OWNER_PID>(buffer, port)
             : TableHasPort<MIB_TCP6TABLE_OWNER_PID>(buffer, port);
}

// A lookup that fails counts as listening, so a live proxy is never cleared.
bool IsPortListening(int port)
{
  for (const ULONG family : {static_cast<ULONG>(AF_INET),
                             static_cast<ULONG>(AF_INET6)})
  {
    if (HasTcpListener(family, port).value_or(true))
    {
      return true;
    }
  }
  return false;
}

// taskkill /f returns once TerminateProcess has been issued, which is before
// the killed Core has released its listening socket.
bool IsPortReleased(int port)
{
  for (int attempt = 0; attempt < 20; attempt++)
  {
    if (!IsPortListening(port))
    {
      return true;
    }
    Sleep(100);
  }
  return false;
}

bool ClearStaleProxyForConnection(
    LPTSTR connection,
    std::map<int, bool>& releasedPorts,
    bool waitForRelease)
{
  std::vector<INTERNET_PER_CONN_OPTION> options(2);
  options[0].dwOption = INTERNET_PER_CONN_FLAGS;
  options[1].dwOption = INTERNET_PER_CONN_PROXY_SERVER;

  INTERNET_PER_CONN_OPTION_LIST list = {};
  list.dwSize = sizeof(list);
  list.pszConnection = connection;
  list.dwOptionCount = static_cast<DWORD>(options.size());
  list.pOptions = options.data();

  DWORD size = sizeof(list);
  if (InternetQueryOption(
          nullptr, INTERNET_OPTION_PER_CONNECTION_OPTION, &list, &size) ==
      FALSE)
  {
    return false;
  }
  const DWORD flags = options[0].Value.dwValue;
  std::wstring server;
  if (options[1].Value.pszValue != nullptr)
  {
    server = options[1].Value.pszValue;
    GlobalFree(options[1].Value.pszValue);
  }

  const auto port = ProxyPort(server);
  if ((flags & PROXY_TYPE_PROXY) == 0 || !port)
  {
    return true;
  }
  auto [released, unchecked] = releasedPorts.try_emplace(*port, false);
  if (unchecked)
  {
    released->second =
        waitForRelease ? IsPortReleased(*port) : !IsPortListening(*port);
  }
  if (!released->second)
  {
    return true;
  }
  return RestoreConnection(connection);
}

}  // namespace

namespace proxy
{

  bool ClearStaleProxy(bool waitForRelease)
  {
    std::map<int, bool> releasedPorts;
    const bool cleared = ForEachConnection(
        [&releasedPorts, waitForRelease](LPTSTR connection)
        {
          return ClearStaleProxyForConnection(
              connection, releasedPorts, waitForRelease);
        });
    const bool settingsNotified = NotifySettingsChanged();
    return cleared && settingsNotified;
  }

  // static
  void ProxyPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarWindows *registrar)
  {
    auto channel =
        std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            registrar->messenger(), "proxy",
            &flutter::StandardMethodCodec::GetInstance());

    auto plugin = std::make_unique<ProxyPlugin>(registrar);

    channel->SetMethodCallHandler(
        [plugin_pointer = plugin.get()](const auto &call, auto result)
        {
          plugin_pointer->HandleMethodCall(call, std::move(result));
        });

    registrar->AddPlugin(std::move(plugin));
  }

  ProxyPlugin::ProxyPlugin(flutter::PluginRegistrarWindows* registrar)
      : registrar_(registrar)
  {
    window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
        [this](HWND window, UINT message, WPARAM wparam, LPARAM lparam)
        {
          return HandleWindowProc(window, message, wparam, lparam);
        });
  }

  ProxyPlugin::~ProxyPlugin()
  {
    if (registrar_ != nullptr)
    {
      registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    }
  }

  bool ProxyPlugin::IsSessionEnding(UINT message, WPARAM wparam)
  {
    return message == WM_ENDSESSION && wparam != FALSE;
  }

  // Shutting Windows down kills the process without running the Dart exit path,
  // so the setting survives into a boot with nothing listening behind it.
  std::optional<LRESULT> ProxyPlugin::HandleWindowProc(
      HWND window, UINT message, WPARAM wparam, LPARAM lparam)
  {
    if (proxy_applied_ && IsSessionEnding(message, wparam))
    {
      proxy_applied_ = !stopProxy();
    }
    return std::nullopt;
  }

  void ProxyPlugin::HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue> &method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
  {
    if (method_call.method_name() == "StopProxy")
    {
      const bool stopped = stopProxy();
      proxy_applied_ = proxy_applied_ && !stopped;
      result->Success(stopped);
    }
    else if (method_call.method_name() == "ClearStaleProxy")
    {
      // The Core of the run that left it died long ago, and polling here
      // would stall the window's thread.
      result->Success(ClearStaleProxy(false));
    }
    else if (method_call.method_name() == "StartProxy")
    {
      auto *arguments = std::get_if<flutter::EncodableMap>(method_call.arguments());
      if (arguments == nullptr)
      {
        result->Error("bad_args", "StartProxy requires argument map");
        return;
      }
      auto portIt = arguments->find(flutter::EncodableValue("port"));
      auto bypassDomainIt = arguments->find(flutter::EncodableValue("bypassDomain"));
      if (portIt == arguments->end() || bypassDomainIt == arguments->end())
      {
        result->Error("bad_args", "StartProxy requires port and bypassDomain");
        return;
      }
      auto *port = std::get_if<int>(&portIt->second);
      auto *bypassDomain = std::get_if<flutter::EncodableList>(&bypassDomainIt->second);
      if (port == nullptr || bypassDomain == nullptr)
      {
        result->Error("bad_args", "StartProxy argument types are invalid");
        return;
      }
      if (*port < kMinProxyPort || *port > kMaxProxyPort)
      {
        result->Error("bad_args", "StartProxy port must be between 1 and 65535");
        return;
      }
      if (!IsStringList(*bypassDomain))
      {
        result->Error(
            "bad_args", "StartProxy bypassDomain must contain only strings");
        return;
      }
      // A start that reports failure can still have written the setting.
      proxy_applied_ = true;
      result->Success(startProxy(*port, *bypassDomain));
    }
    else
    {
      result->NotImplemented();
    }
  }
} // namespace proxy
