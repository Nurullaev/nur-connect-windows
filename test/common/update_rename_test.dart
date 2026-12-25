// The update check against GitHub as it answers today and after the
// repository is renamed to Nurullaev/nur-connect: by the repository's id,
// by its name, and through the quota-free redirects once the API is spent.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/update/asset.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _byId = 'https://api.github.com/repositories/$productRepositoryId';
const _byName = 'https://api.github.com/repos/$productRepository';
const _page = 'https://github.com/$productRepository';
const _renamed = 'https://github.com/Nurullaev/nur-connect';

const _exe = 'NurConnect-windows-amd64-setup.exe';
const _dmg = 'NurConnect-macos-universal.dmg';
const _apk = 'NurConnect-M-android-arm64-v8a.apk';
const _all = [_exe, _dmg, _apk];

/// Answers each URL from a table and records the order they were asked in.
class _Github implements HttpClientAdapter {
  _Github(this.byUrl);

  final Map<String, ResponseBody Function()> byUrl;
  final asked = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    asked.add('${options.method} $url');
    final answer = byUrl[url];
    if (answer == null) {
      return ResponseBody.fromString('not here', 404);
    }
    return answer();
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, {String? link}) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
    if (link != null) 'link': [link],
  },
);

ResponseBody _status(int status) => ResponseBody.fromString('', status);

ResponseBody _redirect(String location, [int status = 302]) =>
    ResponseBody.fromString(
      '',
      status,
      headers: {
        HttpHeaders.locationHeader: [location],
      },
    );

Map<String, dynamic> _release(
  String tag, {
  String repo = productRepository,
  List<String> files = _all,
  bool checksums = true,
}) => {
  'tag_name': tag,
  'prerelease': tag.contains('-'),
  'draft': false,
  'html_url': 'https://github.com/$repo/releases/tag/$tag',
  'assets': [
    for (final name in files) ...[
      {
        'name': name,
        'size': 1000,
        'browser_download_url':
            'https://github.com/$repo/releases/download/$tag/$name',
      },
      if (checksums)
        {
          'name': '$name.sha256',
          'browser_download_url':
              'https://github.com/$repo/releases/download/$tag/$name.sha256',
        },
    ],
  ],
};

void _installed(String version, {String env = 'stable'}) {
  globalState.appEnv = env;
  globalState.packageInfo = PackageInfo(
    appName: 'Nur Connect',
    packageName: 'org.nurconnect.windows',
    version: version,
    buildNumber: '27',
  );
}

(Request, _Github) _request(Map<String, ResponseBody Function()> byUrl) {
  final github = _Github(byUrl);
  return (Request()..dio.httpClientAdapter = github, github);
}

/// The API out of quota for both its addresses.
Map<String, ResponseBody Function()> _quotaSpent(int status) => {
  '$_byId/releases/latest': () => _status(status),
  '$_byName/releases/latest': () => _status(status),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the repository id is the one GitHub gives the repository', () {
    expect(productRepositoryId, 1465836863);
    expect(productRepositoryNames, contains(productRepository));
    expect(productRepositoryNames, contains('Nurullaev/nur-connect'));
  });

  for (final moved in [
    'nurdevteam/nur-connect-windows',
    'nurdevteam/nur-connect',
  ]) {
    group('transferred to $moved', () {
      for (final file in _all) {
        test('the API offers $file by the repository id', () async {
          _installed('1.0.16');
          final (request, github) = _request({
            '$_byId/releases/latest': () =>
                _json(_release('v1.0.17', repo: moved)),
          });

          final release = await request.checkForUpdate(installs: {file});
          expect(release?['tag_name'], 'v1.0.17');
          expect(release?['html_url'], contains(moved));
          expect(github.asked, ['GET $_byId/releases/latest']);
        });
      }

      test('past the quota the old page leads to the new owner', () async {
        _installed('1.0.16');
        final (request, _) = _request({
          ..._quotaSpent(403),
          '$_page/releases/latest': () =>
              _redirect('https://github.com/$moved/releases/latest', 301),
          'https://github.com/$moved/releases/latest': () =>
              _redirect('https://github.com/$moved/releases/tag/v1.0.17'),
          '$_page/releases/download/v1.0.17/$_exe': () => _redirect(
            'https://github.com/$moved/releases/download/v1.0.17/$_exe',
            301,
          ),
        });

        expect(
          (await request.checkForUpdate(installs: {_exe}))?['tag_name'],
          'v1.0.17',
        );
      });
    });
  }

  test('only the known names of the new owner are the app\'s own', () {
    for (final other in [
      'nurdevteam/other',
      'nurdevteam2/nur-connect',
      'nurdev/nur-connect',
      'nurdevteam/nur-connect-mobile',
    ]) {
      expect(
        isProductGitHubUri(
          Uri.parse('https://github.com/$other/releases/tag/v9.9.9'),
        ),
        isFalse,
        reason: other,
      );
    }
  });

  group('the API', () {
    test('is asked by the repository id first', () async {
      _installed('1.0.14');
      final (request, github) = _request({
        '$_byId/releases/latest': () => _json(_release('v1.0.15')),
      });

      expect(
        (await request.checkForUpdate(installs: {_exe}))?['tag_name'],
        'v1.0.15',
      );
      expect(github.asked, ['GET $_byId/releases/latest']);
    });

    test('falls back to the name when the id does not answer', () async {
      _installed('1.0.14');
      final (request, github) = _request({
        '$_byId/releases/latest': () => _status(404),
        '$_byName/releases/latest': () => _json(_release('v1.0.15')),
      });

      expect(
        (await request.checkForUpdate(installs: {_dmg}))?['tag_name'],
        'v1.0.15',
      );
      expect(github.asked, [
        'GET $_byId/releases/latest',
        'GET $_byName/releases/latest',
      ]);
    });

    test('keeps working once the repository is renamed', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        '$_byId/releases/latest': () =>
            _json(_release('v1.0.15', repo: 'Nurullaev/nur-connect')),
      });

      final release = await request.checkForUpdate(installs: {_apk});
      expect(release?['tag_name'], 'v1.0.15');
      expect(
        releasePageOf(release!, repository: productRepository).toString(),
        '$_renamed/releases/tag/v1.0.15',
      );
    });

    test('a spent quota skips the name, which shares it', () async {
      _installed('1.0.14');
      for (final status in [403, 429]) {
        final (request, github) = _request({
          ..._quotaSpent(status),
          '$_page/releases/latest': () =>
              _redirect('$_page/releases/tag/v1.0.15'),
          '$_page/releases/download/v1.0.15/$_exe': () =>
              _redirect('https://release-assets.githubusercontent.com/x'),
        });

        expect(
          (await request.checkForUpdate(installs: {_exe}))?['tag_name'],
          'v1.0.15',
          reason: 'HTTP $status',
        );
        expect(github.asked, isNot(contains('GET $_byName/releases/latest')));
      }
    });

    test('refuses a release the old name serves for someone else', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        '$_byId/releases/latest': () => _status(404),
        '$_byName/releases/latest': () =>
            _json(_release('v9.9.9', repo: 'someone/nur-connect-windows')),
        '$_page/releases/latest': () =>
            _redirect('$_page/releases/tag/v1.0.15'),
      });

      expect(
        (await request.checkForUpdate())?['tag_name'],
        'v1.0.15',
        reason: 'the foreign release is refused and the page decides',
      );
    });

    test('pages of the list follow only the API host', () async {
      _installed('1.0.14');
      final (request, github) = _request({
        '$_byId/releases/latest': () => _json(_release('v1.0.16', files: [])),
        '$_byId/releases?per_page=100': () => _json([
          _release('v1.0.15'),
        ], link: '<https://evil.example/releases?page=2>; rel="next"'),
      });

      expect(
        (await request.checkForUpdate(installs: {_exe}))?['tag_name'],
        'v1.0.15',
      );
      expect(
        github.asked.where((url) => url.contains('evil.example')),
        isEmpty,
      );
    });

    test('drops releases of another repository from the list', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        '$_byId/releases/latest': () => _json(_release('v1.0.16', files: [])),
        '$_byId/releases?per_page=100': () => _json([
          _release('v1.0.17', repo: 'someone/else'),
          _release('v1.0.15'),
        ]),
      });

      expect(
        (await request.checkForUpdate(installs: {_dmg}))?['tag_name'],
        'v1.0.15',
      );
    });
  });

  group('past the quota, the release page', () {
    test('before the rename: one redirect to the tag', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        ..._quotaSpent(403),
        '$_page/releases/latest': () =>
            _redirect('$_page/releases/tag/v1.0.15'),
      });

      expect((await request.checkForUpdate())?['tag_name'], 'v1.0.15');
    });

    test(
      'after the rename: 301 to the new name, then 302 to the tag',
      () async {
        _installed('1.0.14');
        for (final file in _all) {
          final (request, github) = _request({
            ..._quotaSpent(403),
            '$_page/releases/latest': () =>
                _redirect('$_renamed/releases/latest', 301),
            '$_renamed/releases/latest': () =>
                _redirect('$_renamed/releases/tag/v1.0.15'),
            '$_page/releases/download/v1.0.15/$file': () =>
                _redirect('$_renamed/releases/download/v1.0.15/$file', 301),
          });

          expect(
            (await request.checkForUpdate(installs: {file}))?['tag_name'],
            'v1.0.15',
            reason: file,
          );
          // The tag is read off the redirect; the tag page is never fetched.
          expect(
            github.asked,
            isNot(contains('GET $_renamed/releases/tag/v1.0.15')),
          );
        }
      },
    );

    test('takes a relative Location', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        ..._quotaSpent(429),
        '$_page/releases/latest': () =>
            _redirect('/Nurullaev/nur-connect/releases/latest', 301),
        '$_renamed/releases/latest': () => _redirect('tag/v1.0.15'),
      });

      expect((await request.checkForUpdate())?['tag_name'], 'v1.0.15');
    });

    test('works when the API cannot be reached at all', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        '$_byId/releases/latest': () => throw const SocketException('down'),
        '$_byName/releases/latest': () => throw const SocketException('down'),
        '$_page/releases/latest': () =>
            _redirect('$_renamed/releases/latest', 301),
        '$_renamed/releases/latest': () =>
            _redirect('$_renamed/releases/tag/v1.0.15'),
      });

      expect((await request.checkForUpdate())?['tag_name'], 'v1.0.15');
    });

    test('stops at a redirect loop', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        ..._quotaSpent(403),
        '$_page/releases/latest': () =>
            _redirect('$_renamed/releases/latest', 301),
        '$_renamed/releases/latest': () =>
            _redirect('$_page/releases/latest', 301),
      });

      await expectLater(
        request.checkForUpdate(),
        throwsA(
          isA<FormatException>().having((e) => e.message, 'm', 'Redirect loop'),
        ),
      );
    });

    test('stops after a bounded number of hops', () async {
      _installed('1.0.14');
      final (request, github) = _request({
        ..._quotaSpent(403),
        for (var i = 0; i < 20; i++)
          '$_page/releases/latest${i == 0 ? '' : '?hop=$i'}': () =>
              _redirect('$_page/releases/latest?hop=${i + 1}', 301),
      });

      await expectLater(
        request.checkForUpdate(),
        throwsA(isA<FormatException>()),
      );
      expect(
        github.asked.where((u) => u.contains('/releases/latest')).length,
        lessThanOrEqualTo(maxGitHubRedirects + 3),
      );
    });

    test('refuses a redirect to another host or repository', () async {
      _installed('1.0.14');
      for (final location in [
        'https://evil.example/Nurullaev/nur-connect/releases/tag/v9.9.9',
        'http://github.com/Nurullaev/nur-connect/releases/tag/v9.9.9',
        'https://github.com/someone/else/releases/tag/v9.9.9',
        'https://user@github.com/Nurullaev/nur-connect/releases/tag/v9.9.9',
        'https://github.com:8443/Nurullaev/nur-connect/releases/tag/v9.9.9',
      ]) {
        final (request, github) = _request({
          ..._quotaSpent(403),
          '$_page/releases/latest': () => _redirect(location, 301),
        });

        await expectLater(
          request.checkForUpdate(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'm',
              'Redirect leaves the repository',
            ),
          ),
          reason: location,
        );
        expect(github.asked, isNot(contains('GET $location')));
      }
    });

    test('a missing or broken Location is an error, not a guess', () async {
      _installed('1.0.14');
      for (final answer in [
        () => _status(302),
        () => _redirect('http://[broken'),
        () => _status(200),
      ]) {
        final (request, _) = _request({
          ..._quotaSpent(403),
          '$_page/releases/latest': answer,
        });

        await expectLater(
          request.checkForUpdate(),
          throwsA(isA<FormatException>()),
        );
      }
    });

    test('a stable build never takes a pre-release tag this way', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        ..._quotaSpent(403),
        '$_page/releases/latest': () =>
            _redirect('$_page/releases/tag/v1.0.15-pre.1'),
      });

      await expectLater(
        request.checkForUpdate(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'm',
            'Not a stable release tag',
          ),
        ),
      );
    });

    test('passes over a release without this platform\'s file', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        ..._quotaSpent(403),
        '$_page/releases/latest': () =>
            _redirect('$_renamed/releases/latest', 301),
        '$_renamed/releases/latest': () =>
            _redirect('$_renamed/releases/tag/v1.0.15'),
        '$_page/releases/download/v1.0.15/$_apk': () => _status(404),
      });

      expect(await request.checkForUpdate(installs: {_apk}), isNull);
    });
  });

  group('pre-releases past the quota', () {
    test('read the feed through the renamed repository', () async {
      _installed('1.0.15-pre.1', env: 'pre');
      final (request, _) = _request({
        '$_byId/releases?per_page=100': () => _status(403),
        '$_page/releases.atom': () => _redirect('$_renamed/releases.atom', 301),
        '$_renamed/releases.atom': () => ResponseBody.fromString(
          '<link href="$_renamed/releases/tag/v1.0.15-pre.2"/>'
          '<link href="$_renamed/releases/tag/v1.0.16"/>',
          200,
        ),
      });

      expect((await request.checkForUpdate())?['tag_name'], 'v1.0.15-pre.2');
    });

    test('never follow the feed off GitHub', () async {
      _installed('1.0.15-pre.1', env: 'pre');
      final (request, _) = _request({
        '$_byId/releases?per_page=100': () => _status(403),
        '$_page/releases.atom': () =>
            _redirect('https://evil.example/releases.atom', 301),
      });

      await expectLater(
        request.checkForUpdate(),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('versions', () {
    test('1.0.14 is offered 1.0.15', () async {
      _installed('1.0.14');
      final (request, _) = _request({
        '$_byId/releases/latest': () => _json(_release('v1.0.15')),
      });
      expect((await request.checkForUpdate())?['tag_name'], 'v1.0.15');
    });

    test('the same or an older version is not offered', () async {
      for (final installed in ['1.0.15', '1.0.16']) {
        _installed(installed);
        final (request, _) = _request({
          '$_byId/releases/latest': () => _json(_release('v1.0.15')),
        });
        expect(await request.checkForUpdate(), isNull, reason: installed);
      }
    });

    test('stable and pre-release builds keep to their own channel', () async {
      _installed('1.0.15-pre.1', env: 'pre');
      final (pre, _) = _request({
        '$_byId/releases?per_page=100': () =>
            _json([_release('v1.0.16'), _release('v1.0.15-pre.2')]),
      });
      expect((await pre.checkForUpdate())?['tag_name'], 'v1.0.15-pre.2');

      _installed('1.0.14');
      final (stable, _) = _request({
        '$_byId/releases/latest': () => _json(_release('v1.0.15')),
      });
      expect((await stable.checkForUpdate())?['tag_name'], 'v1.0.15');
    });
  });

  group('the files of a renamed release', () {
    const windows = UpdateTarget(UpdateInstallKind.windows, ['amd64']);
    const macos = UpdateTarget(UpdateInstallKind.macos, ['universal']);
    const android = UpdateTarget(UpdateInstallKind.android, [
      'arm64-v8a',
      'universal',
    ]);

    test('download from the new name with their checksums', () {
      final release = _release('v1.0.15', repo: 'Nurullaev/nur-connect');
      for (final target in [windows, macos, android]) {
        final asset = selectUpdateAsset(
          release,
          target,
          repository: productRepository,
          pre: false,
        );
        expect(asset.url.toString(), startsWith('$_renamed/releases/download'));
        expect(asset.checksumUrl.toString(), endsWith('.sha256'));
        expect(isAllowedUpdateUri(asset.url), isTrue);
      }
    });

    test('found by tag alone keep the old name, which GitHub redirects', () {
      final asset = selectUpdateAsset(
        {'tag_name': 'v1.0.15', 'prerelease': false},
        windows,
        repository: productRepository,
        pre: false,
      );
      expect(asset.url.toString(), '$_page/releases/download/v1.0.15/$_exe');
    });

    test('without the file for this platform there is nothing to take', () {
      expect(
        () => selectUpdateAsset(
          _release('v1.0.15', files: [_exe, _dmg]),
          android,
          repository: productRepository,
          pre: false,
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.kind,
            'kind',
            UpdateErrorKind.noAsset,
          ),
        ),
      );
    });

    test('without a checksum there is nothing to take', () {
      expect(
        () => selectUpdateAsset(
          _release('v1.0.15', checksums: false),
          macos,
          repository: productRepository,
          pre: false,
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.kind,
            'kind',
            UpdateErrorKind.noChecksum,
          ),
        ),
      );
    });

    test('a wrong checksum line names no hash for the file', () {
      expect(parseChecksum('${'a' * 64}  other-file.exe', _exe), isNull);
      expect(parseChecksum('not a hash', _exe), isNull);
      expect(parseChecksum('${'b' * 64}  $_exe', _exe), 'b' * 64);
    });
  });
}
