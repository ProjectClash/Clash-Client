import Clash
import ClashClientKit
@testable import ClashClientUI
import XCTest

final class DNSPolicyTests: XCTestCase {
    private let yaml = """
    dns:
      enable: true
      listen: 127.0.0.1:5353
      nameserver: [1.1.1.1]
      proxy-server-nameserver: [9.9.9.9]
      nameserver-policy:
        a.test: [https://doh.pub/dns-query, https://dns.alidns.com/dns-query]
        b.test: [1.1.1.1]
        c.test: 8.8.8.8
        d.test: 9.9.9.9
      proxy-server-nameserver-policy:
        a.test: [4.4.4.4, 8.8.4.4]
        b.test: [9.9.9.9]
        c.test: 1.0.0.1
        d.test: 8.8.8.8
    """

    private typealias List = WritableKeyPath<ClashDNSOverrideDraft, [ClashDNSPolicyEntry]>
    private let lists: [List] = [\.nameserverPolicy, \.proxyServerNameserverPolicy]

    private func parse(_ text: String) throws -> DNSOverrideDraft {
        var error: NSError?
        let json = try XCTUnwrap(ClashYamlToJSON(text, &error), error?.localizedDescription ?? "")
        return DNSOverrideDraft(patchJSON: json.value)
    }

    // Persist a real scheme page, reopen it with the configuration library, and
    // reimport the core's YAML so that neither in-memory rows nor JSON alone can pass.
    private func reopen(_ json: String) throws -> DNSOverrideDraft {
        var scheme = ConfigurationRuleScheme(label: "Test", kind: .custom, sourceID: "local")
        scheme.pageJSON = json
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(scheme.id)
        defer { try? FileManager.default.removeItem(at: file) }
        try JSONEncoder().encode(scheme).write(to: file, options: .atomic)
        let decoded = try JSONDecoder().decode(ConfigurationRuleScheme.self, from: Data(contentsOf: file))
        let page = try XCTUnwrap(ConfigurationSchemePage.of(decoded))
        var error: NSError?
        let exported = try XCTUnwrap(ClashJSONToYaml(page.serialized(), &error))
        return try parse(exported.value)
    }

    func testReorderBothPoliciesAcrossReopen() throws {
        let original = try parse(yaml)
        for list in lists {
            var draft = original.sharedDraft
            var rows = ClashIdentifiedRows(count: 4)
            let ids = rows.current(for: draft[keyPath: list]).map(\.id)
            rows.movePolicy(ids[2], relativeTo: ids[0], after: false, in: &draft[keyPath: list])
            rows.movePolicy(ids[3], relativeTo: ids[2], after: true, in: &draft[keyPath: list])
            XCTAssertEqual(draft[keyPath: list].map(\.key), ["c.test", "d.test", "a.test", "b.test"])
            XCTAssertEqual(rows.index(of: ids[3]), 1)
            let json = try original.patchJSON(applying: draft)
            XCTAssertEqual(try reopen(json).sharedDraft, draft)
            XCTAssertEqual(OverridePatch(patchJSON: json).dnsGet("listen") as String?, "127.0.0.1:5353")
            XCTAssertEqual(try parse(yaml).sharedDraft, original.sharedDraft)
        }
    }

    func testLibraryCommitRecompositionAndProfileIsolation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConfigurationLibraryStore(directory: directory)
        let source = ConfigurationSourceRecord(label: "Local", origin: .file("local.yaml"), nodeCount: 1)
        let document = """
        {"proxies":[{"name":"Local","type":"http","server":"127.0.0.1","port":8080}],"rules":["MATCH,DIRECT"]}
        """
        let payload = ConfigurationSourcePayload(record: source, original: Data(document.utf8), documentJSON: document)
        let reference = ConfigurationSourceVersion(source)
        let original = try parse(yaml)
        var snapshot = try store.snapshot()
        snapshot.schemePageRevision = ConfigurationLibraryStore.currentSchemePageRevision
        snapshot.sources.append(source)
        for label in ["First", "Second"] {
            var scheme = ConfigurationRuleScheme(label: label, kind: .custom, sourceID: source.id)
            scheme.pageJSON = try original.patchJSON(applying: original.sharedDraft)
            snapshot.rules.append(scheme)
            snapshot.recipes.append(ConfigurationRecipe(
                label: label, sources: [reference], ruleSchemeID: scheme.id, ruleSource: reference
            ))
        }
        let initial = try store.commit(snapshot, payloads: [payload], expectedGeneration: snapshot.generation)
        let profileID = initial.recipes[0].id
        var draft = original.sharedDraft
        draft.nameserverPolicy.swapAt(3, 0)
        draft.proxyServerNameserverPolicy.swapAt(2, 1)
        let edited = OverridePatch(patchJSON: try original.patchJSON(applying: draft))
        let update = try store.prepareSchemePageEdit(profileID: profileID, expectedGeneration: initial.generation) {
            $0 = $0.setting(path: ["dns"], to: edited.topLevelNode("dns"))
        }
        let composed = try XCTUnwrap(update.compositions[profileID]?.document)
        XCTAssertEqual(DNSOverrideDraft(patchJSON: composed.serialized()).sharedDraft, draft)
        _ = try store.commit(update.candidate, payloads: update.payloads, expectedGeneration: initial.generation)
        let reopened = try ConfigurationLibraryStore(directory: directory).snapshot()
        for recipe in reopened.recipes {
            let scheme = try XCTUnwrap(reopened.rules.first { $0.id == recipe.ruleSchemeID })
            let settings = try ConfigurationSchemePage.effective(of: recipe, scheme: scheme)
            var restored = OverridePatch(patchJSON: "{}")
            restored.setTopLevelNode("dns", settings.dns)
            XCTAssertEqual(try reopen(restored.patchJSON).sharedDraft,
                           recipe.id == profileID ? draft : original.sharedDraft)
        }
    }

    func testMoveUpDownBottomAndBoundaries() throws {
        var entries = try parse(yaml).sharedDraft.nameserverPolicy
        let initial = entries
        var rows = ClashIdentifiedRows(count: entries.count)
        let ids = rows.current(for: entries).map(\.id)
        rows.swapAt(0, -1, in: &entries)
        rows.swapAt(3, 4, in: &entries)
        rows.movePolicy(UUID(), relativeTo: ids[1], after: false, in: &entries)
        XCTAssertEqual(entries, initial)
        rows.swapAt(2, 1, in: &entries)
        XCTAssertEqual(entries[1], initial[2])
        rows.swapAt(1, 2, in: &entries)
        XCTAssertEqual(entries, initial)
        rows.movePolicy(ids[0], relativeTo: ids[3], after: true, in: &entries)
        XCTAssertEqual(entries.last, initial.first)
        XCTAssertEqual(rows.index(of: ids[0]), 3)
    }

    func testRenamePreservesResolverOrderAndRepresentation() throws {
        let original = try parse(yaml)
        for list in lists {
            var draft = original.sharedDraft
            draft[keyPath: list][0].key = "+.example.com"
            draft[keyPath: list][1].key = "geosite:cn"
            draft[keyPath: list][2].key = "rule-set:my-rules"
            let saved = try reopen(original.patchJSON(applying: draft))
            XCTAssertEqual(saved.sharedDraft, draft)
            let entries = saved.sharedDraft[keyPath: list]
            XCTAssertEqual(entries[0].resolvers, original.sharedDraft[keyPath: list][0].resolvers)
            XCTAssertEqual(entries[1].valueWasArray, true)
            XCTAssertNil(entries[2].valueWasArray)
            XCTAssertEqual(entries.prefix(3).map { ClashDNSPolicyMatchKind.split($0.key).kind },
                           [.domain, .geosite, .ruleSet])
            var updated = saved.sharedDraft
            updated[keyPath: list][0].key = "+.example.org"
            XCTAssertEqual(try reopen(saved.patchJSON(applying: updated)).sharedDraft, updated)
        }
    }

    func testDuplicateInvalidAndCancelledEdits() throws {
        let original = try parse(yaml)
        for list in lists {
            var draft = original.sharedDraft
            let entries = draft[keyPath: list]
            for key in ["", "b.test", "B.test", "bad..test", "bad name", "https://bad.test",
                        "x.*y.test", "a.+.test", "+", "geosite:cn", "rule-set:other"] {
                XCTAssertNotNil(ClashDNSPolicyKey.editError(for: key, replacing: 0, in: entries))
            }
            XCTAssertNil(ClashDNSPolicyKey.editError(for: "+.example.org", replacing: 0, in: entries))
            XCTAssertNotNil(ClashDNSPolicyKey.editError(
                for: "rule-set:missing", replacing: 0, in: entries, ruleProviders: .known([:])
            ))
            XCTAssertEqual(draft, original.sharedDraft)
            for key in ["", "b.test", "bad..test", "a.+.test", "bad name"] {
                draft[keyPath: list][0].key = key
                XCTAssertThrowsError(try original.patchJSON(applying: draft))
            }
        }
    }

    func testMalformedMappingIsNotSilentlyRewritten() {
        let original = DNSOverrideDraft(patchJSON: #"{"dns":{"nameserver-policy":{"a.test":["1.1.1.1",42]}}}"#)
        var draft = original.sharedDraft
        draft.nameserverPolicy[0].key = "b.test"
        XCTAssertThrowsError(try original.patchJSON(applying: draft))
    }

    func testGeoSiteRuleSetAndDomainVariants() {
        let entries = ["geosite:cn", "rule-set:work", ".example.com"].map {
            ClashDNSPolicyEntry(key: $0, resolvers: ["1.1.1.1"])
        }
        let providers = ClashDNSRuleProviders.known(["work": "domain", "ip": "ipcidr", "Other": "classical"])
        XCTAssertNil(ClashDNSPolicyKey.editError(for: "geosite:us", replacing: 0, in: entries))
        XCTAssertNotNil(ClashDNSPolicyKey.editError(for: "geosite:", replacing: 0, in: entries))
        XCTAssertNil(ClashDNSPolicyKey.editError(for: "rule-set:Other", replacing: 1, in: entries, ruleProviders: providers))
        for key in ["rule-set:ip", "rule-set:missing"] {
            XCTAssertNotNil(ClashDNSPolicyKey.editError(for: key, replacing: 1, in: entries, ruleProviders: providers))
        }
        for key in [".example.org", "+.example.org", "*.test", "a.*.test", "a.test,b.test"] {
            XCTAssertNil(ClashDNSPolicyKey.editError(for: key, replacing: 2, in: entries))
        }
    }

    func testLegacyOverrideMergeWithInheritedSettings() throws {
        let original = try parse(yaml)
        var draft = original.sharedDraft
        draft.nameserverPolicy.reverse()
        draft.proxyServerNameserverPolicy.reverse()
        let patch = try original.patchJSON(applying: draft)
        var error: NSError?
        let result = try XCTUnwrap(ClashMergeOverrideForIOS(
            "mode: rule\ndns:\n  prefer-h3: true\n", "{\"patch\":\(patch)}", &error
        ))
        let merged = try parse(result.value).sharedDraft
        XCTAssertEqual(merged.preferH3, .on)
        XCTAssertEqual(merged.nameserverPolicy, draft.nameserverPolicy)
        XCTAssertEqual(merged.proxyServerNameserverPolicy, draft.proxyServerNameserverPolicy)
    }

    func testEmptySingleAndLargeLists() throws {
        let original = DNSOverrideDraft(patchJSON: "{}")
        var draft = original.sharedDraft
        XCTAssertTrue(draft.nameserverPolicy.isEmpty)
        draft.nameserverPolicy = [ClashDNSPolicyEntry(key: "one.test", resolvers: ["1.1.1.1"])]
        var rows = ClashIdentifiedRows(count: 1)
        let only = try XCTUnwrap(rows.current(for: draft.nameserverPolicy).first)
        rows.movePolicy(only.id, relativeTo: only.id, after: true, in: &draft.nameserverPolicy)
        let single = try reopen(original.patchJSON(applying: draft))
        XCTAssertEqual(single.sharedDraft, draft)
        draft.nameserverPolicy = (0..<1_000).map {
            ClashDNSPolicyEntry(key: "host-\($0).test", resolvers: ["1.1.1.1"])
        }
        rows.resync(count: draft.nameserverPolicy.count)
        let ids = rows.current(for: draft.nameserverPolicy)
        rows.movePolicy(ids[999].id, relativeTo: ids[0].id, after: false, in: &draft.nameserverPolicy)
        XCTAssertEqual(draft.nameserverPolicy.first?.key, "host-999.test")
        XCTAssertEqual(try reopen(single.patchJSON(applying: draft)).sharedDraft, draft)
    }

    func testLegacyCodable() throws {
        let data = Data(#"{"key":"example.com","resolvers":["1.1.1.1"]}"#.utf8)
        let entry = try JSONDecoder().decode(ClashDNSPolicyEntry.self, from: data)
        XCTAssertEqual(entry, ClashDNSPolicyEntry(key: "example.com", resolvers: ["1.1.1.1"]))
    }

    func testQueryPrefillAndManualInput() throws {
        let original = try parse(yaml)
        for list in lists {
            let draft = original.sharedDraft
            XCTAssertEqual(ClashDNSPolicyKey.queryHost(draft[keyPath: list][0].key), "a.test")
            for value in ["+.example.com", "*.example.com", ".example.com", "geosite:cn",
                          "rule-set:my-rules", "a.test,b.test", "invalid:", "https://example.com",
                          "127.0.0.1", "bad..name", ""] {
                XCTAssertNil(ClashDNSPolicyKey.queryHost(value))
            }
            XCTAssertEqual(ClashDNSPolicyKey.queryHost(" www.example.org "), "www.example.org")
            XCTAssertEqual(draft, original.sharedDraft)
        }
    }

    func testExistingQueryResults() {
        let result = ClashDNSQueryResult(
            rawResponse: #"{"Answer":[{"type":1,"data":"192.0.2.1"},{"type":28,"data":"2001:db8::1"}]}"#,
            errorMessage: nil
        )
        XCTAssertEqual(result.answers.compactMap(\.type), [1, 28])
        XCTAssertEqual(result.answers.compactMap(\.data), ["192.0.2.1", "2001:db8::1"])
        let error = ClashDNSQueryResult(rawResponse: nil, errorMessage: "timeout")
        XCTAssertTrue(error.answers.isEmpty)
        XCTAssertEqual(error.errorMessage, "timeout")
    }
}
