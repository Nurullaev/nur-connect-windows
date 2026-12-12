import 'dart:convert';
import 'dart:typed_data';

import 'protocol.dart';
import 'string.dart';

enum SubscriptionImportIssue {
  invalidLink,

  /// A web address without its `https://`, or with the start cut off.
  missingScheme,
  emptyResponse,
  wrongFormat,
  invalidConfig,
  unsupportedProxyType,
  deviceLimit,
  deviceUnsupported,
}

/// Never retains a subscription URL, response body or Core diagnostic.
final class SubscriptionImportException implements Exception {
  const SubscriptionImportException(
    this.issue, {
    this.providerHeaders = const {},
    this.told = false,
  });

  final SubscriptionImportIssue issue;

  /// The panel's own headers on a refusal: its explanation and its links.
  final Map<String, String> providerHeaders;

  /// The refusal was already explained in a dialog of its own.
  final bool told;

  /// This failure, marked as already explained.
  SubscriptionImportException get asTold => SubscriptionImportException(
    issue,
    providerHeaders: providerHeaders,
    told: true,
  );

  bool get isRefusal =>
      issue == SubscriptionImportIssue.deviceLimit ||
      issue == SubscriptionImportIssue.deviceUnsupported;

  @override
  String toString() => 'SubscriptionImportException(${issue.name})';
}

/// The same parser is used by text, clipboard, QR and OS import links.
String subscriptionLinkFromInput(String input) {
  final text = input.trim();
  if (text.isEmpty || RegExp(r'\s').hasMatch(text)) {
    throw const SubscriptionImportException(
      SubscriptionImportIssue.invalidLink,
    );
  }
  if (text.isShareLink) return text;
  final uri = Uri.tryParse(text);
  if (uri != null && protocolSchemes.contains(uri.scheme)) {
    final List<String>? urls;
    try {
      urls = uri.queryParametersAll['url'];
    } on FormatException {
      throw const SubscriptionImportException(
        SubscriptionImportIssue.invalidLink,
      );
    }
    if (uri.host != 'install-config' || urls == null || urls.length != 1) {
      throw const SubscriptionImportException(
        SubscriptionImportIssue.invalidLink,
      );
    }
    return _subscriptionUrl(urls.single.trim());
  }
  return _subscriptionUrl(text);
}

String _subscriptionUrl(String text) {
  final uri = Uri.tryParse(text);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      RegExp(r'\s').hasMatch(text)) {
    throw SubscriptionImportException(
      _lacksScheme(text)
          ? SubscriptionImportIssue.missingScheme
          : SubscriptionImportIssue.invalidLink,
    );
  }
  try {
    if (uri.hasPort && (uri.port <= 0 || uri.port > 65535)) {
      throw const SubscriptionImportException(
        SubscriptionImportIssue.invalidLink,
      );
    }
  } on FormatException {
    throw const SubscriptionImportException(
      SubscriptionImportIssue.invalidLink,
    );
  }
  return text;
}

/// `host.tld/path` with no scheme, or a scheme cut short at its start
/// (`ttps://`, `tps://`, `ps://`, `s://`, `://`): copied without the beginning.
bool _lacksScheme(String text) {
  final cut = RegExp(
    r'^(?:h?t?t?p?s?)://(.+)$',
    caseSensitive: false,
  ).firstMatch(text);
  final rest = cut?.group(1) ?? (text.contains('://') ? null : text);
  if (rest == null) return false;
  final uri = Uri.tryParse('https://$rest');
  return uri != null &&
      uri.host.contains('.') &&
      RegExp(
        r'^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$',
        caseSensitive: false,
      ).hasMatch(uri.host);
}

/// An early format check, followed by the Core's full validation. Encrypted
/// age content and YAML stay untouched; valid Mihomo JSON is also accepted.
void checkSubscriptionResponse(Uint8List bytes) {
  final text = utf8
      .decode(bytes, allowMalformed: true)
      .replaceFirst('\uFEFF', '')
      .trim();
  if (text.isEmpty) {
    throw const SubscriptionImportException(
      SubscriptionImportIssue.emptyResponse,
    );
  }
  if (text.startsWith('<')) {
    throw const SubscriptionImportException(
      SubscriptionImportIssue.wrongFormat,
    );
  }
  if (text.startsWith('{') || text.startsWith('[')) {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const SubscriptionImportException(
        SubscriptionImportIssue.wrongFormat,
      );
    }
    if (json is! Map ||
        (!json.containsKey('proxies') &&
            !json.containsKey('proxy-providers') &&
            !json.containsKey('proxy-groups') &&
            !json.containsKey('rules'))) {
      throw const SubscriptionImportException(
        SubscriptionImportIssue.wrongFormat,
      );
    }
  }
}

/// A first import's failure, already worded for the user.
class SubscriptionImportFailure implements Exception {
  const SubscriptionImportFailure(this.message);

  final String message;

  @override
  String toString() => message;
}
