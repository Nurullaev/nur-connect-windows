import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a 502 suggests checking the link only for a first import', () async {
    final l10n = await AppLocalizations.load(const Locale('ru'));
    final request = RequestOptions(path: 'https://example.test/private-token');
    final error = DioException.badResponse(
      statusCode: 502,
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: 502),
    );
    final message = subscriptionImportErrorMessage(
      error,
      l10n,
      firstImport: true,
    );
    const coreError = CoreMethodException(
      code: 'request_bad_response',
      message: 'Bad Gateway: private-token',
      details: {'statusCode': 502},
    );
    expect(
      subscriptionImportErrorMessage(coreError, l10n, firstImport: true),
      message,
    );
    expect(message, contains('502'));
    expect(message, contains('ссылка'));
    expect(message, isNot(contains('private-token')));
    expect(
      subscriptionImportErrorMessage(error, l10n),
      l10n.networkServerError(502),
    );
    expect(isTransientNetworkError(error), isTrue);
  });

  test('normalizes direct, OS, clipboard and QR imports consistently', () {
    const url = 'https://example.test/sub/private?key=one%2Btwo';
    final wrapped = Uri(
      scheme: 'nurconnect-win',
      host: 'install-config',
      queryParameters: {'url': url},
    ).toString();
    expect(subscriptionLinkFromInput('  $url  '), url);
    expect(subscriptionLinkFromInput(wrapped), url);
    expect(profileUrlFromQrCodes(['not a link', wrapped]), url);
    expect(
      subscriptionLinkFromInput('trojan://pass@example.test:443#One'),
      startsWith('trojan://'),
    );
  });

  test('rejects ambiguous, nested, foreign and non-HTTP import targets', () {
    for (final input in [
      '',
      'https://',
      'https://example.test:0/sub',
      'https://example.test:70000/sub',
      'ftp://example.test/sub',
      'https://example.test/a\nhttps://example.test/b',
      'other://install-config?url=https%3A%2F%2Fexample.test',
      'nurconnect-win://install-config?url=file%3A%2F%2F%2Fsecret',
      'nurconnect-win://install-config?url=https%3A%2F%2Fa.test&url=https%3A%2F%2Fb.test',
    ]) {
      expect(
        () => subscriptionLinkFromInput(input),
        throwsA(isA<SubscriptionImportException>()),
      );
    }
  });

  test('Nur Connect M links import like the desktop ones', () {
    const url = 'https://example.test/sub/private';
    final link = Uri(
      scheme: 'nurconnect-m',
      host: 'install-config',
      queryParameters: {'url': url},
    ).toString();
    expect(subscriptionLinkFromInput(link), url);
  });

  test('a web address without its https:// asks for the whole link', () {
    for (final input in [
      'subs.example.com/abc',
      'subs.example.com:8443/abc',
      'ttps://subs.example.com/abc',
      'tps://subs.example.com/abc',
      's://subs.example.com/abc',
      '://subs.example.com/abc',
    ]) {
      expect(
        () => subscriptionLinkFromInput(input),
        throwsA(
          isA<SubscriptionImportException>().having(
            (e) => e.issue,
            input,
            SubscriptionImportIssue.missingScheme,
          ),
        ),
      );
    }
    for (final input in [
      'not-a-host/abc',
      '192.168.1.1/abc',
      'ftp://example.test/sub',
      'wireguard://key@example.com:51820',
      'https://',
    ]) {
      expect(
        () => subscriptionLinkFromInput(input),
        throwsA(
          isA<SubscriptionImportException>().having(
            (e) => e.issue,
            input,
            SubscriptionImportIssue.invalidLink,
          ),
        ),
      );
    }
  });

  test('rejects empty, HTML and Xray JSON without leaking response text', () {
    for (final body in [
      '',
      '\uFEFF \n',
      '<!DOCTYPE html><p>private-token</p>',
      '{"outbounds":[]}',
      '[{"outbounds":[]}]',
    ]) {
      expect(
        () => checkSubscriptionResponse(Uint8List.fromList(utf8.encode(body))),
        throwsA(
          isA<SubscriptionImportException>().having(
            (e) => e.toString().contains('private-token'),
            'no body in error',
            false,
          ),
        ),
      );
    }
  });

  test('leaves YAML, age ciphertext and Mihomo JSON for Core validation', () {
    for (final body in [
      'proxies: []',
      'age-encryption.org/v1\n-> X25519 data',
      '{"proxies":[]}',
      '{"proxy-providers":{}}',
    ]) {
      expect(
        () => checkSubscriptionResponse(Uint8List.fromList(utf8.encode(body))),
        returnsNormally,
      );
    }
  });

  test(
    'import errors hide unknown transport details and do not infer expiry',
    () async {
      final l10n = await AppLocalizations.load(const Locale('en'));
      final error = DioException(
        requestOptions: RequestOptions(
          path: 'https://example.test/private-token',
        ),
        message: 'private-token',
      );
      expect(
        subscriptionImportErrorMessage(error, l10n),
        isNot(contains('private-token')),
      );
      final denied = DioException.badResponse(
        statusCode: 403,
        requestOptions: error.requestOptions,
        response: Response(
          requestOptions: error.requestOptions,
          statusCode: 403,
        ),
      );
      expect(
        subscriptionImportErrorMessage(denied, l10n),
        l10n.networkBadResponseError(403),
      );
      expect(
        subscriptionImportErrorMessage(denied, l10n),
        isNot(contains('expired')),
      );
    },
  );
}
