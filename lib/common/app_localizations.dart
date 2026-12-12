import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/common/network_error.dart';
import 'package:fl_clash/common/subscription_import.dart';
import 'package:fl_clash/core/desktop/launch_policy.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/provider_headers.dart';
import 'package:fl_clash/ui/l10n.dart';
import 'package:flutter/widgets.dart';

final currentAppLocalizations = AppLocalizations.current;

class AppUiLocalizations implements UiLocalizations {
  const AppUiLocalizations(this._localizations);

  static const LocalizationsDelegate<UiLocalizations> delegate =
      _AppUiLocalizationsDelegate();

  final AppLocalizations _localizations;

  @override
  String get back => _localizations.back;

  @override
  String get cancel => _localizations.cancel;

  @override
  String get clearSearch => _localizations.clearSearch;

  @override
  String get close => _localizations.close;

  @override
  String get hidePassword => _localizations.hidePassword;

  @override
  String get more => _localizations.more;

  @override
  String get noSearchResults => _localizations.noSearchResults;

  @override
  String get reset => _localizations.reset;

  @override
  String get search => _localizations.search;

  @override
  String get showLess => _localizations.showLess;

  @override
  String get showMore => _localizations.showMore;

  @override
  String get showPassword => _localizations.showPassword;

  @override
  String get sort => _localizations.sort;

  @override
  String get submit => _localizations.submit;
}

class _AppUiLocalizationsDelegate
    extends LocalizationsDelegate<UiLocalizations> {
  const _AppUiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.delegate.isSupported(locale);

  @override
  Future<UiLocalizations> load(Locale locale) =>
      AppLocalizations.load(locale).then(AppUiLocalizations.new);

  @override
  bool shouldReload(_AppUiLocalizationsDelegate old) => false;
}

String? coreLaunchBlockedMessage(
  Object error,
  AppLocalizations appLocalizations,
) {
  if (!isPolicyBlockedLaunch(error)) {
    return null;
  }
  return switch (smartAppControlStateReader()) {
    SmartAppControlState.on || SmartAppControlState.evaluation =>
      appLocalizations.coreBlockedBySmartAppControlTip,
    _ => appLocalizations.coreBlockedByPolicyTip(launchOsError(error)!),
  };
}

String userFacingErrorMessage(Object error, AppLocalizations appLocalizations) {
  if (error is SubscriptionImportFailure) {
    return error.message;
  }
  if (error is SubscriptionImportException) {
    return subscriptionImportErrorMessage(error, appLocalizations);
  }
  return networkErrorMessage(error, appLocalizations) ??
      coreLaunchBlockedMessage(error, appLocalizations) ??
      switch (error) {
        AgeSecretKeyRequiredException() =>
          appLocalizations.ageSecretKeyRequiredTip,
        CoreMethodException(code: 'rule_set_empty') =>
          appLocalizations.ruleSetEmptyTip,
        CoreMethodException(code: 'rule_set_mixed') =>
          appLocalizations.ruleSetMixedTip,
        CoreMethodException(code: 'rule_set_invalid') =>
          appLocalizations.ruleSetInvalidTip,
        CoreMethodException(code: 'unsupported_proxy_type') =>
          appLocalizations.nurImportUnsupportedProxyType,
        CoreMethodException(:final message) => message,
        _ => error.toString(),
      };
}

/// Keep only distinct, usable links actually supplied by the panel.
List<({String label, String url})> deviceLimitActions(
  ProviderHeaders headers,
  AppLocalizations l10n,
) {
  final links = <String, String>{};
  void add(String? value, String label) {
    if (value == null) return;
    final url = telegramWebLink(value) ?? value;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      return;
    }
    links.putIfAbsent(url, () => label);
  }

  add(headers.botUrl, l10n.nurBot);
  add(headers.accountUrl, l10n.nurCabinet);
  add(headers.supportUrl, l10n.support);
  return [for (final link in links.entries) (label: link.value, url: link.key)];
}

/// Import failures must not expose a URL token or a line of a downloaded config.
/// A [firstImport] has no saved profile to keep, so it is not promised one.
String subscriptionImportErrorMessage(
  Object error,
  AppLocalizations l10n, {
  bool firstImport = false,
}) {
  if (error is SubscriptionImportException) {
    return switch (error.issue) {
      SubscriptionImportIssue.invalidLink => l10n.invalidLinkTip,
      SubscriptionImportIssue.missingScheme => l10n.nurImportMissingScheme,
      SubscriptionImportIssue.emptyResponse => l10n.nurImportEmptyResponse,
      SubscriptionImportIssue.wrongFormat => l10n.nurImportWrongFormat,
      SubscriptionImportIssue.invalidConfig =>
        firstImport
            ? l10n.nurImportInvalidConfigFirst
            : l10n.nurImportInvalidConfig,
      SubscriptionImportIssue.unsupportedProxyType =>
        l10n.nurImportUnsupportedProxyType,
      SubscriptionImportIssue.deviceLimit => l10n.deviceLimitReached,
      SubscriptionImportIssue.deviceUnsupported =>
        l10n.deviceIdUnsupportedTitle,
    };
  }
  if (error is AgeSecretKeyRequiredException) {
    return l10n.ageSecretKeyRequiredTip;
  }
  if (firstImport && networkResponseStatus(error) == 502) {
    return l10n.nurImportBadGateway;
  }
  return networkErrorMessage(error, l10n, includeDetails: false) ??
      l10n.nurImportFailed;
}

String delayFailureText(int delay, AppLocalizations appLocalizations) {
  return delay == delayTimedOutValue
      ? appLocalizations.timeout
      : appLocalizations.delayFailed;
}

Locale? getLocaleForString(String? localString) {
  if (localString == null) return null;
  final localSplit = localString.split('_');
  if (localSplit.length == 1) {
    return Locale(localSplit[0]);
  }
  if (localSplit.length == 2) {
    return Locale(localSplit[0], localSplit[1]);
  }
  if (localSplit.length == 3) {
    return Locale.fromSubtags(
      languageCode: localSplit[0],
      scriptCode: localSplit[1],
      countryCode: localSplit[2],
    );
  }
  return null;
}
