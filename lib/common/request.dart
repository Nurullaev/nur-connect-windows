import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/download_adapter.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/foundation.dart' show compute, visibleForTesting;

class Request {
  late final Dio dio;
  late final Dio _clashDio;
  late final Dio _subscriptionDio;

  ProviderReader? _read;

  void attach(ProviderReader read) {
    _read = read;
  }

  Request() {
    dio = Dio(BaseOptions(headers: {'User-Agent': browserUa}));
    _clashDio = Dio();
    _subscriptionDio = Dio();
    resetClient();
  }

  String _findProxy(Uri uri) {
    final read = _read;
    if (read == null) {
      return 'DIRECT';
    }
    return FlClashHttpOverrides.findProxyForReader(read, uri);
  }

  bool _allowBadCertificate(
    X509Certificate certificate,
    String host,
    int port,
  ) {
    final read = _read;
    return read != null &&
        FlClashHttpOverrides.allowBadCertificateForReader(
          read,
          certificate,
          host,
          port,
        );
  }

  /// The adapter keeps the first HttpClient it makes, under whatever
  /// HttpOverrides held then; a test that changes them starts a new one.
  @visibleForTesting
  void resetClient() {
    _clashDio.httpClientAdapter.close(force: true);
    _subscriptionDio.httpClientAdapter.close(force: true);
    _clashDio.httpClientAdapter = _http1Adapter();
    _subscriptionDio.httpClientAdapter = DownloadAdapter(
      userAgent: () => globalState.ua,
      findProxy: _findProxy,
      allowBadCertificate: _allowBadCertificate,
      http1: _http1Adapter(),
    );
  }

  IOHttpClientAdapter _http1Adapter() => IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      client.findProxy = (uri) {
        client.userAgent = globalState.ua;
        return _findProxy(uri);
      };
      return client;
    },
  );

  Future<Response<T>> _download<T>(
    Dio client,
    String url,
    ResponseType responseType, {
    Duration timeout = downloadTimeoutDuration,
    Map<String, String> headers = const {},
  }) {
    final target = downloadTarget(url);
    final cancelToken = CancelToken();
    var oversized = false;
    return client
        .getUri<T>(
          target.uri,
          options: Options(
            responseType: responseType,
            headers: {...headers, ...target.headers},
            // Nothing asks for a range, so a 206 is a cut-off copy.
            validateStatus: (status) =>
                status != null &&
                status >= 200 &&
                status < 300 &&
                status != HttpStatus.partialContent,
          ),
          cancelToken: cancelToken,
          onReceiveProgress: (received, total) {
            if (received > maxDownloadBytes || total > maxDownloadBytes) {
              oversized = true;
              cancelToken.cancel();
            }
          },
        )
        .catchError(
          (Object _) =>
              throw MessageException(currentAppLocalizations.downloadTooLarge),
          test: (_) => oversized,
        )
        .timeout(
          timeout,
          onTimeout: () {
            cancelToken.cancel();
            throw DioException.receiveTimeout(
              timeout: timeout,
              requestOptions: RequestOptions(path: url),
            );
          },
        );
  }

  Future<Response<Uint8List>> getFileResponseForUrl(
    String url, {
    Duration timeout = downloadTimeoutDuration,
    Map<String, String> headers = const {},
  }) => _getBytes(_clashDio, url, timeout: timeout, headers: headers);

  Future<Response<Uint8List>> getSubscriptionResponseForUrl(
    String url, {
    Duration timeout = downloadTimeoutDuration,
    Map<String, String> headers = const {},
  }) => _getBytes(_subscriptionDio, url, timeout: timeout, headers: headers);

  Future<Response<Uint8List>> _getBytes(
    Dio client,
    String url, {
    required Duration timeout,
    required Map<String, String> headers,
  }) async {
    try {
      return await _download<Uint8List>(
        client,
        url,
        ResponseType.bytes,
        timeout: timeout,
        headers: headers,
      );
    } catch (e) {
      commonPrint.log(
        'getFileResponseForUrl error ${compactError(e)}',
        logLevel: LogLevel.warning,
      );
      rethrow;
    }
  }

  Future<Response<String>> getTextResponseForUrl(String url) async {
    try {
      return await _download<String>(_clashDio, url, ResponseType.plain);
    } catch (e) {
      commonPrint.log(
        'getTextResponseForUrl error ${compactError(e)}',
        logLevel: LogLevel.warning,
      );
      rethrow;
    }
  }

  /// Null when this build is current; throws when GitHub cannot be asked.
  ///
  /// [installs] names the files this copy can update itself from. Windows
  /// and macOS share the releases, so one may come out for the other alone:
  /// a release without any of them is passed over for the newest one that
  /// has one, and never offers a download that is not there.
  Future<Map<String, dynamic>?> checkForUpdate({
    Set<String> installs = const {},
  }) async {
    final release = globalState.isPre
        ? await latestPrerelease(installs: installs)
        : await latestRelease(installs: installs);
    if (release == null) {
      return null;
    }
    final remoteVersion = release['tag_name'] as String;
    final version = globalState.packageInfo.displayVersion;
    final hasUpdate =
        compareVersions(remoteVersion.replaceAll('v', ''), version) > 0;
    return hasUpdate ? release : null;
  }

  /// A pre-release installs as its own app, which a stable release would not
  /// upgrade, so it only hears of newer pre-releases.
  @visibleForTesting
  Future<Map<String, dynamic>?> latestPrerelease({
    Set<String> installs = const {},
  }) async {
    try {
      return newestPrerelease(await _releases(), installs: installs);
    } on DioException catch (error) {
      commonPrint.log(
        'releases API failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
    final feed = await _gitHubPage('releases.atom');
    return _withDownload(
      newestPrereleaseInFeed(feed.body ?? ''),
      installs: installs,
    );
  }

  /// The release API asked by the repository's id, which outlives a rename,
  /// then by its name. A spent quota is the same for both, so it goes
  /// straight on to the quota-free fallbacks.
  Future<Response<T>> _api<T>(String path) async {
    try {
      return await dio.get<T>(
        'https://api.github.com/repositories/$productRepositoryId/$path',
        options: Options(responseType: ResponseType.json),
      );
    } on DioException catch (error) {
      if (isQuotaFailure(error)) {
        rethrow;
      }
      commonPrint.log(
        'release API by id failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
    return dio.get<T>(
      'https://api.github.com/repos/$repository/$path',
      options: Options(responseType: ResponseType.json),
    );
  }

  /// A page of the app's own repository on github.com, with every redirect
  /// followed by hand: each hop must stay on HTTPS github.com and on
  /// [productRepositoryNames]. Returns the body with the URL it came from,
  /// or the first redirect that [stopAt] accepts, without asking it.
  Future<({Uri uri, String? body})> _gitHubPage(
    String path, {
    bool Function(Uri uri)? stopAt,
  }) async {
    var current = Uri.parse('https://github.com/$repository/$path');
    final seen = <String>{};
    for (var hop = 0; hop <= maxGitHubRedirects; hop++) {
      if (!isProductGitHubUri(current)) {
        throw FormatException('Redirect leaves the repository', '$current');
      }
      if (!seen.add(current.toString())) {
        throw FormatException('Redirect loop', '$current');
      }
      if (stopAt?.call(current) ?? false) {
        return (uri: current, body: null);
      }
      final response = await dio.getUri<String>(
        current,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (status) => status != null && status < 400,
        ),
      );
      final status = response.statusCode ?? 0;
      if (status < 300) {
        return (uri: current, body: response.data);
      }
      final location = response.headers.value(HttpHeaders.locationHeader);
      final next = location == null ? null : Uri.tryParse(location.trim());
      if (next == null) {
        throw FormatException('No release tag in the redirect', location);
      }
      current = current.resolveUri(next);
    }
    throw FormatException('Too many redirects', '$current');
  }

  Future<List<dynamic>> _releases() async {
    final releases = <dynamic>[];
    // The first page goes through [_api]; later ones follow its Link header.
    String? next = '';
    for (var page = 0; next != null && page < _releasePages; page++) {
      final response = page == 0
          ? await _api<List<dynamic>>('releases?per_page=100')
          : await dio.get<List<dynamic>>(
              next,
              options: Options(responseType: ResponseType.json),
            );
      releases.addAll(
        (response.data ?? const []).where(
          (release) => release is! Map || isProductRelease(release),
        ),
      );
      next = nextPageOf(response.headers.value('link'));
      if (next != null && !_isGitHubApi(next)) {
        next = null;
      }
    }
    return releases;
  }

  static bool _isGitHubApi(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == 'api.github.com' &&
        uri.userInfo.isEmpty &&
        (!uri.hasPort || uri.port == 443);
  }

  /// The release page redirect still answers once the hourly API quota is spent.
  /// Null when no stable release carries any of [installs].
  @visibleForTesting
  Future<Map<String, dynamic>?> latestRelease({
    Set<String> installs = const {},
  }) async {
    try {
      final response = await _api<Map<String, dynamic>>('releases/latest');
      final latest = response.data!;
      if (isProductRelease(latest)) {
        if (carriesInstall(latest, installs) != false) {
          return latest;
        }
        return newestStableRelease(await _releases(), installs: installs);
      }
      // Only the name could lead elsewhere; the release page decides then.
      commonPrint.log(
        'latest release API named another repository: ${latest['html_url']}',
        logLevel: LogLevel.warning,
      );
    } on DioException catch (error) {
      commonPrint.log(
        'latest release API failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
    // A rename answers 301 to the new name, which answers 302 to the tag.
    final page = await _gitHubPage(
      'releases/latest',
      stopAt: (uri) => releaseTagOf(uri) != null,
    );
    final tag = releaseTagOf(page.uri);
    if (tag == null) {
      throw FormatException('No release tag in the redirect', '${page.uri}');
    }
    if (!_stableTag.hasMatch(tag)) {
      throw FormatException('Not a stable release tag', tag);
    }
    return _withDownload({'tag_name': tag}, installs: installs);
  }

  /// A release known by its tag alone, as the quota-free fallbacks give it,
  /// is kept unless every one of [installs] is missing from it. Only a 404
  /// says a file is missing; any other answer leaves the download to tell.
  Future<Map<String, dynamic>?> _withDownload(
    Map<String, dynamic>? release, {
    required Set<String> installs,
  }) async {
    final tag = release?['tag_name'];
    if (release == null || installs.isEmpty || tag is! String) {
      return release;
    }
    for (final name in installs) {
      try {
        final response = await dio.head<void>(
          'https://github.com/$repository/releases/download/$tag/$name',
          options: Options(
            followRedirects: false,
            validateStatus: (status) => status != null,
          ),
        );
        if (response.statusCode != HttpStatus.notFound) {
          return release;
        }
      } on DioException {
        return release;
      }
    }
    return null;
  }
}

final request = Request();

const _releasePages = 5;

/// How many redirects a github.com page may take: a rename adds one to the
/// release redirect, and a second rename another.
const maxGitHubRedirects = 5;

/// A spent or throttled API quota, which the name-based API shares.
bool isQuotaFailure(DioException error) {
  final status = error.response?.statusCode;
  return status == HttpStatus.forbidden || status == HttpStatus.tooManyRequests;
}

/// Whether [uri] is HTTPS github.com within one of [productRepositoryNames].
bool isProductGitHubUri(Uri uri) {
  final segments = uri.pathSegments;
  return uri.scheme == 'https' &&
      uri.host.toLowerCase() == 'github.com' &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443) &&
      segments.length >= 2 &&
      _isProductRepository('${segments[0]}/${segments[1]}');
}

bool _isProductRepository(String name) {
  final lower = name.toLowerCase();
  return productRepositoryNames.any((known) => known.toLowerCase() == lower);
}

/// The tag a github.com release URL of the app's repository names.
String? releaseTagOf(Uri uri) {
  if (!isProductGitHubUri(uri)) {
    return null;
  }
  final segments = uri.pathSegments;
  if (segments.length != 5 ||
      segments[2] != 'releases' ||
      segments[3] != 'tag' ||
      segments[4].isEmpty) {
    return null;
  }
  return segments[4];
}

/// A release the API names as the app's own, or one that names no page at
/// all. A release whose page is another repository's is not offered, should
/// the old name ever answer for someone else.
bool isProductRelease(Map release) {
  final page = release['html_url'];
  if (page == null) {
    return true;
  }
  final uri = page is String ? Uri.tryParse(page) : null;
  return uri != null && isProductGitHubUri(uri);
}

/// The app's own pre-release tags; Core builds and other releases share the
/// list under tags compareVersions cannot read.
final _prereleaseTag = RegExp(r'^v\d+\.\d+\.\d+-pre\.\d+$');

Map<String, dynamic>? newestPrerelease(
  List<dynamic> releases, {
  Set<String> installs = const {},
}) => _newestRelease(
  releases,
  prerelease: true,
  tagPattern: _prereleaseTag,
  installs: installs,
);

final _stableTag = RegExp(r'^v\d+\.\d+\.\d+$');

Map<String, dynamic>? newestStableRelease(
  List<dynamic> releases, {
  Set<String> installs = const {},
}) => _newestRelease(
  releases,
  prerelease: false,
  tagPattern: _stableTag,
  installs: installs,
);

Map<String, dynamic>? _newestRelease(
  List<dynamic> releases, {
  required bool prerelease,
  required RegExp tagPattern,
  required Set<String> installs,
}) {
  Map<String, dynamic>? newest;
  for (final release in releases) {
    if (release is! Map<String, dynamic> ||
        (release['prerelease'] == true) != prerelease ||
        release['draft'] == true ||
        carriesInstall(release, installs) == false) {
      continue;
    }
    final tag = release['tag_name'];
    if (tag is! String || !tagPattern.hasMatch(tag)) {
      continue;
    }
    if (newest == null || _newer(tag, newest['tag_name'] as String)) {
      newest = release;
    }
  }
  return newest;
}

/// Whether [release] lists one of [installs]: null when it lists no files
/// at all, and true when there is nothing to look for.
bool? carriesInstall(Map<String, dynamic> release, Set<String> installs) {
  if (installs.isEmpty) {
    return true;
  }
  final assets = release['assets'];
  if (assets is! List) {
    return null;
  }
  return assets.any(
    (asset) => asset is Map && installs.contains(asset['name']),
  );
}

/// The releases feed, which is not rate limited, names tags but not which
/// are pre-releases; the app's pre-release tags say so themselves.
Map<String, dynamic>? newestPrereleaseInFeed(String feed) {
  String? newest;
  for (final match in RegExp(r'/releases/tag/([^"<\s]+)').allMatches(feed)) {
    final tag = Uri.decodeComponent(match.group(1)!);
    if (_prereleaseTag.hasMatch(tag) &&
        (newest == null || _newer(tag, newest))) {
      newest = tag;
    }
  }
  return newest == null ? null : {'tag_name': newest};
}

String? nextPageOf(String? link) {
  if (link == null) {
    return null;
  }
  for (final part in link.split(',')) {
    final match = RegExp(r'<([^>]+)>;\s*rel="next"').firstMatch(part);
    if (match != null) {
      return match.group(1);
    }
  }
  return null;
}

bool _newer(String tag, String than) =>
    compareVersions(_versionOfTag(tag), _versionOfTag(than)) > 0;

String _versionOfTag(String tag) => tag.replaceFirst(RegExp('^v'), '');

/// How a host let a download down: [soft] when it may be back in a moment,
/// [hard] when the host itself is gone or no longer serves the resource.
enum HostFailure { soft, hard }

const _goneStatuses = {HttpStatus.notFound, HttpStatus.gone};

/// Errno of a name that does not resolve or a port nobody listens on, on
/// macOS and Linux (glibc), then Windows.
const _hardSocketErrors = {8, -2, -3, -5, 61, 111, 11001, 11004, 10061};

HostFailure hostFailureOf(Object error) {
  final cause = error is DioException ? error.error ?? error : error;
  final hard = switch (cause) {
    MessageException() => true,
    SubscriptionImportException(
      issue: SubscriptionImportIssue.invalidConfig ||
          SubscriptionImportIssue.unsupportedProxyType ||
          SubscriptionImportIssue.wrongFormat,
    ) =>
      true,
    HandshakeException() || CertificateException() => true,
    SocketException(:final osError, :final message) =>
      _hardSocketErrors.contains(osError?.errorCode) ||
          message.contains('Failed host lookup') ||
          message.contains('Connection refused'),
    DioException(type: DioExceptionType.badCertificate) => true,
    DioException(type: DioExceptionType.badResponse, :final response) =>
      _goneStatuses.contains(response?.statusCode),
    _ => false,
  };
  return hard ? HostFailure.hard : HostFailure.soft;
}

/// Some subscription servers send a gzip or zlib body without saying so in
/// Content-Encoding, which is the only signal dart:io decompresses on.
Future<Uint8List> decompressDownload(Uint8List bytes) async {
  if (_unlabeledCodecOf(bytes) == null) {
    return bytes;
  }
  final inflated = await compute(decompressUnlabeled, bytes);
  if (inflated == null) {
    throw MessageException(currentAppLocalizations.downloadTooLarge);
  }
  return inflated;
}

@visibleForTesting
Uint8List? decompressUnlabeled(
  Uint8List bytes, {
  int limit = maxDownloadBytes,
}) {
  final codec = _unlabeledCodecOf(bytes);
  if (codec == null) {
    return bytes;
  }
  final output = _CappedSink(limit);
  try {
    codec.decoder.startChunkedConversion(output)
      ..add(bytes)
      ..close();
  } on _OutputTooLarge {
    return null;
  } on FormatException {
    return bytes;
  }
  return output.bytes.takeBytes();
}

Codec<List<int>, List<int>>? _unlabeledCodecOf(Uint8List bytes) =>
    switch (bytes) {
      [0x1f, 0x8b, ...] => gzip,
      [0x78, final flags, ...] when (0x78 << 8 | flags) % 31 == 0 => zlib,
      _ => null,
    };

final class _OutputTooLarge implements Exception {
  const _OutputTooLarge();
}

final class _CappedSink implements Sink<List<int>> {
  _CappedSink(this.limit);

  final int limit;
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > limit) {
      throw const _OutputTooLarge();
    }
    bytes.add(chunk);
  }

  @override
  void close() {}
}

/// dart:io turns [Uri.userInfo] into Basic credentials still percent-encoded.
@visibleForTesting
({Uri uri, Map<String, Object> headers}) downloadTarget(String url) {
  final uri = url.webUri ?? Uri.parse(url);
  if (uri.userInfo.isEmpty) {
    return (uri: uri, headers: const {});
  }
  final credentials = uri.userInfo.split(':').map(_decodeUserInfo).join(':');
  return (
    uri: uri.replace(userInfo: ''),
    headers: {
      HttpHeaders.authorizationHeader:
          'Basic ${base64.encode(utf8.encode(credentials))}',
    },
  );
}

String _decodeUserInfo(String value) {
  try {
    return Uri.decodeComponent(value);
  } on ArgumentError {
    return value;
  }
}

String? getFileNameForDisposition(String? disposition) {
  if (disposition == null) return null;
  final parseValue = HeaderValue.parse(disposition);
  final parameters = parseValue.parameters;
  final fileNamePointKey = parameters.keys.firstWhere(
    (key) => key == 'filename*',
    orElse: () => '',
  );
  if (fileNamePointKey.isNotEmpty) {
    final res = parameters[fileNamePointKey]?.split("''") ?? [];
    if (res.length >= 2) {
      return Uri.decodeComponent(res[1]);
    }
  }
  final fileNameKey = parameters.keys.firstWhere(
    (key) => key == 'filename',
    orElse: () => '',
  );
  if (fileNameKey.isEmpty) return null;
  return parameters[fileNameKey];
}
