import 'package:collection/collection.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

/// Keep GLOBAL internal: it still owns picks when global routing is active.
/// Rule routing presents the subscription groups, with GLOBAL as flat fallback.
List<Group> nurConnectServerGroups(List<Group> groups, Mode mode) {
  final global = groups.where((g) => g.name == GroupName.GLOBAL.name).toList();
  if (mode == Mode.global && global.isNotEmpty) return global;
  final subscription = groups
      .where((g) => g.name != GroupName.GLOBAL.name)
      .toList();
  return subscription.isNotEmpty ? subscription : groups;
}

/// What GLOBAL carries when nothing was picked there, since mihomo starts it on
/// DIRECT: the panel's server group, else the subscription's first group, else
/// its first server. A plain selector is followed to the server it has chosen,
/// so the home names that server; an automatic group is kept as it is.
String? defaultGlobalTarget(List<Group> groups, [String? serverGroup]) {
  final global = groups.getGroup(GroupName.GLOBAL.name);
  if (global == null) return null;
  final members = [
    for (final proxy in global.all)
      if (!isBuiltinOutbound(proxy.name) && proxy.name != GroupName.GLOBAL.name)
        proxy.name,
  ];
  if (members.isEmpty) return null;
  final groupName =
      serverGroup != null &&
          members.contains(serverGroup) &&
          groups.getGroup(serverGroup) != null
      ? serverGroup
      : members.firstWhereOrNull((name) => groups.getGroup(name) != null);
  if (groupName == null) return members.first;
  final group = groups.getGroup(groupName)!;
  final now = group.now;
  if (group.type == GroupType.Selector &&
      now != null &&
      now.isNotEmpty &&
      !isBuiltinOutbound(now) &&
      members.contains(now)) {
    return now;
  }
  return groupName;
}

/// The servers listed for [group]. GLOBAL also carries the subscription's
/// groups: a plain selector among them only repeats servers already listed
/// and reads as one more server, so it is left out, while an automatic group
/// stays a choice of its own. [groups] is every group, hidden ones included.
List<Proxy> nurConnectServerChoices(Group group, List<Group> groups) {
  final selectors = {
    if (group.name == GroupName.GLOBAL.name)
      for (final item in groups)
        if (item.type == GroupType.Selector) item.name,
  };
  return [
    for (final proxy in group.all)
      if (!isBuiltinOutbound(proxy.name) && !selectors.contains(proxy.name))
        proxy,
  ];
}

/// The group the server list shows: the one the user opened, else the
/// panel's server group, as the home and the servers page pick it.
Group? nurServerGroup(
  List<Group> sorted, {
  String? currentGroupName,
  String? serverGroup,
}) =>
    sorted.firstWhereOrNull((item) => item.name == currentGroupName) ??
    sorted.panelServerGroup(serverGroup);

/// A group that picks its own server, such as url-test or fallback.
bool isAutomaticGroup(Group? group) =>
    group != null &&
    const {
      GroupType.URLTest,
      GroupType.Fallback,
      GroupType.LoadBalance,
    }.contains(group.type);

/// One server menu for the menu bar, made of what the app's own server list
/// shows: the [group] it picks from, its [automatic] choices first, then the
/// [servers]; a group of servers such as one country stays a single entry.
/// [others] are the remaining groups a subscription offers apart, none of
/// which is already a choice here.
typedef NurTrayServers = ({
  Group group,
  List<Proxy> automatic,
  List<Proxy> servers,
  List<Group> others,
});

NurTrayServers? nurTrayServers({
  required List<Group> sorted,
  required List<Group> all,
  String? currentGroupName,
  String? serverGroup,
}) {
  final group = nurServerGroup(
    sorted,
    currentGroupName: currentGroupName,
    serverGroup: serverGroup,
  );
  if (group == null) return null;
  final seen = <String>{};
  final automatic = <Proxy>[];
  final servers = <Proxy>[];
  for (final proxy in nurConnectServerChoices(group, all)) {
    if (!seen.add(proxy.name)) continue;
    (isAutomaticGroup(all.getGroup(proxy.name)) ? automatic : servers).add(
      proxy,
    );
  }
  return (
    group: group,
    automatic: automatic,
    servers: servers,
    others: [
      for (final item in sorted)
        if (item.name != group.name && !seen.contains(item.name)) item,
    ],
  );
}
