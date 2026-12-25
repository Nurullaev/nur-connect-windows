package core

import (
	"testing"

	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/rules"
	"github.com/metacubex/mihomo/rules/common"
)

// The rules lib/common/split_tunnel.dart writes for a macOS app, against the
// process paths the Core reports for one that connects through its helpers.
func TestSplitTunnelMacosRules(t *testing.T) {
	const contents = "/Applications/Termius.app/Contents/"
	termius := []*C.Metadata{
		{Process: "Termius", ProcessPath: contents + "MacOS/Termius"},
		{Process: "Termius Helper", ProcessPath: contents + "Frameworks/Termius Helper.app/Contents/MacOS/Termius Helper"},
		{Process: "Termius Helper (Renderer)", ProcessPath: contents + "Frameworks/Termius Helper (Renderer).app/Contents/MacOS/Termius Helper (Renderer)"},
	}
	others := []*C.Metadata{
		{Process: "node", ProcessPath: "/opt/homebrew/bin/node"},
		{Process: "NotTermius", ProcessPath: "/Applications/NotTermius.app/Contents/MacOS/NotTermius"},
		{},
	}
	for _, test := range []struct {
		rule   string
		inside bool
	}{
		{"PROCESS-PATH-WILDCARD,*/Termius.app/*,DIRECT", true},
		{"NOT,((PROCESS-PATH-WILDCARD,*/Termius.app/*)),DIRECT", false},
		{"NOT,((OR,((PROCESS-NAME,Termius),(PROCESS-PATH-WILDCARD,*/Termius.app/*)))),DIRECT", false},
		{"NOT,((OR,((PROCESS-NAME-WILDCARD,Termius Helper ?Renderer?),(PROCESS-PATH-WILDCARD,*/Termius.app/*)))),DIRECT", false},
	} {
		tp, payload, target, params := common.ParseRulePayload(test.rule, true)
		rule, err := rules.ParseRule(tp, payload, target, params, nil)
		if err != nil {
			t.Fatalf("%s: %v", test.rule, err)
		}
		if rule.Adapter() != "DIRECT" {
			t.Errorf("%s goes to %q", test.rule, rule.Adapter())
		}
		for _, metadata := range termius {
			if got, _ := rule.Match(metadata, C.RuleMatchHelper{}); got != test.inside {
				t.Errorf("%s on %q = %v", test.rule, metadata.Process, got)
			}
		}
		for _, metadata := range others {
			if got, _ := rule.Match(metadata, C.RuleMatchHelper{}); got == test.inside {
				t.Errorf("%s on %q = %v", test.rule, metadata.Process, got)
			}
		}
	}

	rule, err := rules.ParseRule("PROCESS-NAME-WILDCARD", "Termius Helper ?Renderer?", "DIRECT", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	for i, metadata := range termius {
		if got, _ := rule.Match(metadata, C.RuleMatchHelper{}); got != (i == 2) {
			t.Errorf("name wildcard on %q = %v", metadata.Process, got)
		}
	}
}

// WebTorrent downloads in a helper, and file systems differ in letter case.
func TestSplitTunnelMacosTorrentRules(t *testing.T) {
	for _, test := range []struct {
		pattern, path string
		match         bool
	}{
		{"*/WebTorrent.app/*", "/Applications/WebTorrent.app/Contents/Frameworks/WebTorrent Helper (Renderer).app/Contents/MacOS/WebTorrent Helper (Renderer)", true},
		{"*/qBittorrent.app/*", "/Users/me/Applications/qbittorrent.app/Contents/MacOS/qbittorrent", true},
		{"*/uTorrent.app/*", "/Applications/uTorrent Web.app/Contents/MacOS/utweb", false},
		{"*/uTorrent Web.app/*", "/Applications/uTorrent Web.app/Contents/MacOS/utweb", true},
	} {
		rule, err := rules.ParseRule("PROCESS-PATH-WILDCARD", test.pattern, "DIRECT", nil, nil)
		if err != nil {
			t.Fatal(err)
		}
		if got, _ := rule.Match(&C.Metadata{ProcessPath: test.path}, C.RuleMatchHelper{}); got != test.match {
			t.Errorf("%s on %s = %v", test.pattern, test.path, got)
		}
	}

	rule, err := rules.ParseRule("PROCESS-NAME-WILDCARD", "TorrServer-*", "DIRECT", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	for name, want := range map[string]bool{"TorrServer-darwin-arm64": true, "TorrServer-gst-darwin-amd64": true, "node": false} {
		if got, _ := rule.Match(&C.Metadata{Process: name}, C.RuleMatchHelper{}); got != want {
			t.Errorf("TorrServer-* on %s = %v", name, got)
		}
	}
}
