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
