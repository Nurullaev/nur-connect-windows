import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'clash_config.dart';
import 'provider_headers.dart';

part 'generated/profile.freezed.dart';
part 'generated/profile.g.dart';

typedef ValidateConfig =
    Future<String> Function(String path, String ageSecretKey);

/// Past DateTime's last moment, 8.64e15 ms, an expiry would throw where shown.
const _maxExpireSeconds = 8640000000000;

int _validExpire(num seconds) =>
    seconds > 0 && seconds <= _maxExpireSeconds ? seconds.toInt() : 0;

@freezed
abstract class SubscriptionInfo with _$SubscriptionInfo {
  const factory SubscriptionInfo({
    @Default(0) int upload,
    @Default(0) int download,
    @Default(0) int total,
    @JsonKey(fromJson: _validExpire) @Default(0) int expire,
  }) = _SubscriptionInfo;

  factory SubscriptionInfo.fromJson(Map<String, Object?> json) =>
      _$SubscriptionInfoFromJson(json);

  factory SubscriptionInfo.formHString(String? info) {
    if (info == null) return const SubscriptionInfo();
    final Map<String, int> map = {};
    for (final field in info.split(';')) {
      final separator = field.indexOf('=');
      if (separator == -1) continue;
      final value = _parseCount(field.substring(separator + 1).trim());
      if (value != null) {
        map[field.substring(0, separator).trim().toLowerCase()] = value;
      }
    }
    return SubscriptionInfo(
      upload: map['upload'] ?? 0,
      download: map['download'] ?? 0,
      total: map['total'] ?? 0,
      expire: _validExpire(map['expire'] ?? 0),
    );
  }

  static int? _parseCount(String value) {
    final count = int.tryParse(value);
    if (count != null) return count;
    final decimal = double.tryParse(value);
    return decimal != null && decimal.isFinite ? decimal.truncate() : null;
  }
}

extension SubscriptionInfoExt on SubscriptionInfo {
  double? get usage =>
      total > 0 ? ((upload + download) / total).clamp(0.0, 1.0) : null;

  DateTime? get expireDate =>
      expire > 0 ? DateTime.fromMillisecondsSinceEpoch(expire * 1000) : null;
}

@freezed
abstract class Profile with _$Profile {
  const factory Profile({
    required int id,
    @Default(ProfileType.file) ProfileType type,
    @Default('') String label,
    String? currentGroupName,
    @Default('') String url,
    @Default('') String ageSecretKey,
    DateTime? lastUpdateDate,
    required Duration autoUpdateDuration,
    SubscriptionInfo? subscriptionInfo,
    @Default(true) bool autoUpdate,
    @Default({}) Map<String, String> selectedMap,
    @Default({}) Set<String> unfoldSet,
    @Default(ExtendType.standard) ExtendType extendType,
    int? scriptId,
    String? matchTarget,
    int? order,
    @Default(ProfileOverrides())
    @JsonKey(fromJson: ProfileOverrides.safeFromJson)
    ProfileOverrides overrides,

    /// The subscription's response headers, lower-cased, see [providerHeaderNames].
    @Default({}) Map<String, String> providerHeaders,

    /// Whether downloads carry the device id headers a panel binds by.
    @Default(true) bool sendDeviceHeaders,
  }) = _Profile;

  factory Profile.fromJson(Map<String, Object?> json) =>
      _$ProfileFromJson(json);

  factory Profile.normal({
    String? label,
    String url = '',
    bool sendDeviceHeaders = true,
  }) {
    final id = snowflake.id;
    return Profile(
      type: url.isEmpty ? ProfileType.file : ProfileType.url,
      label: label ?? '',
      url: url,
      id: id,
      autoUpdateDuration: defaultUpdateDuration,
      sendDeviceHeaders: sendDeviceHeaders,
    );
  }

  factory Profile.custom({String? label}) {
    return Profile(
      id: snowflake.id,
      type: ProfileType.custom,
      label: label ?? '',
      lastUpdateDate: DateTime.now(),
      autoUpdate: false,
      autoUpdateDuration: defaultUpdateDuration,
    );
  }
}

/// A profile leaving out one of the global rules its extension would add.
@freezed
abstract class DisabledRule with _$DisabledRule {
  const factory DisabledRule({required int profileId, required int ruleId}) =
      _DisabledRule;
}

extension ProfilesExt on List<Profile> {
  Profile? getProfile(int? profileId) {
    final index = indexWhere((profile) => profile.id == profileId);
    return index == -1 ? null : this[index];
  }

  Profile optimizeLabel(Profile profile) {
    return profile.copyWith(
      label: uniqueLabelFor(
        profile.label,
        fallback: profile.defaultLabel,
        taken: (label) =>
            any((item) => item.label == label && item.id != profile.id),
      ),
    );
  }
}

extension ProfileExtension on Profile {
  SubscriptionImportIssue? get accessRefusal {
    final metadata = ProviderHeaders(providerHeaders);
    if (metadata.deviceLimitReached) return SubscriptionImportIssue.deviceLimit;
    if (metadata.deviceIdUnsupported) {
      return SubscriptionImportIssue.deviceUnsupported;
    }
    return null;
  }

  /// The plan's end has passed; a panel then serves notices, not servers.
  bool isExpiredAt(DateTime now) {
    final expire = subscriptionInfo?.expire ?? 0;
    return expire > 0 && expire * 1000 <= now.millisecondsSinceEpoch;
  }

  String get realLabel => label.takeFirstValid([defaultLabel]);

  String get defaultLabel => url.webUri?.host ?? id.toString();

  String get exportFileName {
    final label = realLabel;
    final lower = label.toLowerCase();
    if (lower.endsWith('.yaml') || lower.endsWith('.yml')) {
      return label;
    }
    return '$label.yaml';
  }

  String get updatingKey => 'profile_$id';

  // In milliseconds: an interval a panel sent may pass DateTime's last moment.
  bool? get isAutoUpdateDue => switch (lastUpdateDate) {
    null => null,
    final last =>
      last.millisecondsSinceEpoch + autoUpdateDuration.inMilliseconds <
          DateTime.now().millisecondsSinceEpoch,
  };

  /// The database keeps [lastUpdateDate] only to the second.
  ({
    String url,
    String ageSecretKey,
    bool sendDeviceHeaders,
    int? lastUpdateSeconds,
  })
  get fileRevision => (
    url: url,
    ageSecretKey: ageSecretKey,
    sendDeviceHeaders: sendDeviceHeaders,
    lastUpdateSeconds: switch (lastUpdateDate) {
      final date? => date.millisecondsSinceEpoch ~/ 1000,
      null => null,
    },
  );

  Future<bool> get isMissingFile async =>
      type == ProfileType.url && !await (await _getFile(false)).exists();

  Future<File> _getFile([bool autoCreate = true]) async {
    final path = await appPath.getProfilePath(id.toString());
    final file = File(path);
    final isExists = await file.exists();
    if (!isExists && autoCreate) {
      return file.create(recursive: true);
    }
    return file;
  }

  Future<File> get file async {
    return _getFile();
  }

  /// Downloads from [url], then from the panel's fallback hosts in order; a
  /// hard failure of [url] moves the profile onto the host that answered.
  Future<Profile> update({
    required ValidateConfig validate,
    SubscriptionFetch? fetch,
    DeviceHeaders? deviceHeaders,
    bool Function()? isCurrent,
  }) async {
    fetch ??= request.getSubscriptionResponseForUrl;
    final sent = sendDeviceHeaders
        ? await (deviceHeaders ?? deviceIdentity.headers)()
        : const <String, String>{};
    final Object firstError;
    final StackTrace firstTrace;
    try {
      return await _updateFrom(
        url,
        validate,
        fetch,
        sent,
        downloadTimeoutDuration,
        isCurrent,
      );
    } on ProfileUpdateSupersededException {
      rethrow;
    } on SubscriptionImportException catch (error, trace) {
      if (error.isRefusal) rethrow;
      firstError = error;
      firstTrace = trace;
    } catch (error, trace) {
      firstError = error;
      firstTrace = trace;
    }
    final fallbacks = headers.fallbackUrlsOf(Uri.tryParse(url) ?? Uri());
    if (fallbacks.isEmpty) {
      Error.throwWithStackTrace(firstError, firstTrace);
    }
    final failure = hostFailureOf(firstError);
    commonPrint.log(
      'subscription host failed (${failure.name}): ${compactError(firstError)}',
      logLevel: LogLevel.warning,
    );
    for (final fallback in fallbacks) {
      try {
        final updated = await _updateFrom(
          fallback.toString(),
          validate,
          fetch,
          sent,
          fallbackTimeoutDuration,
          isCurrent,
        );
        commonPrint.log(
          'subscription served by ${fallback.host}'
          '${failure == HostFailure.hard ? ', profile moved there' : ''}',
        );
        return failure == HostFailure.hard
            ? updated.copyWith(url: fallback.toString())
            : updated;
      } on ProfileUpdateSupersededException {
        rethrow;
      } catch (error) {
        if (error is SubscriptionImportException && error.isRefusal) rethrow;
        commonPrint.log(
          'fallback ${fallback.host} failed: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
      }
    }
    Error.throwWithStackTrace(firstError, firstTrace);
  }

  Future<Profile> _updateFrom(
    String url,
    ValidateConfig validate,
    SubscriptionFetch fetch,
    Map<String, String> headers,
    Duration timeout,
    bool Function()? isCurrent,
  ) async {
    final Response<Uint8List> response;
    try {
      response = await fetch(url, timeout: timeout, headers: headers);
    } on DioException catch (error, trace) {
      // Some panels refuse a device with an HTTP error status; the refusal
      // in its headers then wins over the bare status.
      final failed = error.response;
      if (error.type == DioExceptionType.badResponse && failed != null) {
        _throwRefusal(providerHeadersOf(failed.headers.map));
      }
      Error.throwWithStackTrace(error, trace);
    }
    final disposition = response.headers.value('content-disposition');
    final userinfo = response.headers.value('subscription-userinfo');
    final providerHeaders = providerHeadersOf(response.headers.map);
    _throwRefusal(providerHeaders);
    final bytes = await decompressDownload(response.data ?? Uint8List(0));
    checkSubscriptionResponse(bytes);
    try {
      return await copyWith(
        label: label.takeFirstValid([
          ProviderHeaders(providerHeaders).title,
          getFileNameForDisposition(disposition),
          defaultLabel,
        ]),
        subscriptionInfo: SubscriptionInfo.formHString(userinfo),
        providerHeaders: providerHeaders,
        autoUpdateDuration:
            ProviderHeaders(providerHeaders).updateInterval ??
            autoUpdateDuration,
      ).saveFile(bytes, validate: validate, isCurrent: isCurrent);
    } on CoreMethodException catch (error) {
      if (error.code != 'unsupported_proxy_type') rethrow;
      throw const SubscriptionImportException(
        SubscriptionImportIssue.unsupportedProxyType,
      );
    } on MessageException {
      // Core errors may include a line of the config with credentials.
      throw const SubscriptionImportException(
        SubscriptionImportIssue.invalidConfig,
      );
    }
  }

  /// The publishing rename is sync, so nothing runs between [isCurrent] and it.
  Future<Profile> saveFile(
    Uint8List bytes, {
    required ValidateConfig validate,
    bool Function()? isCurrent,
  }) async {
    final target = await _getFile(false);
    final staging = File('${target.path}.$uniqueId.tmp');
    try {
      await staging.safeWriteAsBytes(bytes);
      final message = await validate(staging.path, ageSecretKey);
      if (message.isNotEmpty) {
        throw MessageException(message);
      }
      if (isCurrent != null && !isCurrent()) {
        throw const ProfileUpdateSupersededException();
      }
      staging.renameSync(target.path);
    } catch (_) {
      await staging.safeDelete();
      rethrow;
    }
    return copyWith(lastUpdateDate: DateTime.now());
  }
}

/// Throws the panel's device refusal carried in [providerHeaders], if any.
void _throwRefusal(Map<String, String> providerHeaders) {
  final metadata = ProviderHeaders(providerHeaders);
  if (metadata.deviceLimitReached) {
    throw SubscriptionImportException(
      SubscriptionImportIssue.deviceLimit,
      providerHeaders: providerHeaders,
    );
  }
  if (metadata.deviceIdUnsupported) {
    throw SubscriptionImportException(
      SubscriptionImportIssue.deviceUnsupported,
      providerHeaders: providerHeaders,
    );
  }
}

typedef SubscriptionFetch =
    Future<Response<Uint8List>> Function(
      String url, {
      Duration timeout,
      Map<String, String> headers,
    });

typedef DeviceHeaders = Future<Map<String, String>> Function();

const fallbackTimeoutDuration = Duration(seconds: 10);

const providerHeaderNames = {
  'announce',
  'support-url',
  'profile-title',
  'profile-web-page-url',
  'bot-url',
  'account-url',
  'sub-expire',
  'sub-expire-button-link',
  'new-domain',
  'banner-text',
  'banner-button-text',
  'banner-button-url',
  'hide-settings',
  'hide-url',
  'profile-update-interval',
  'x-hwid-max-devices-reached',
  'x-hwid-not-supported',
};

const providerHeaderPrefix = 'flclashx-';

/// The subscription's own headers, keys lower-cased, first value kept.
Map<String, String> providerHeadersOf(Map<String, List<String>> headers) {
  return {
    for (final MapEntry(:key, :value) in headers.entries)
      if (value.isNotEmpty)
        if (providerHeaderNames.contains(key.toLowerCase()) ||
            key.toLowerCase().startsWith(providerHeaderPrefix))
          key.toLowerCase(): value.first,
  };
}
