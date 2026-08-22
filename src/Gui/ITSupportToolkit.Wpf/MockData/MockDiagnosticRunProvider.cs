using ITSupportToolkit.Core.Abstractions;
using ITSupportToolkit.Core.Contracts;

namespace ITSupportToolkit.Wpf.MockData;

public sealed class MockDiagnosticRunProvider : IDiagnosticRunProvider
{
    public Task<DiagnosticRunTransportEnvelopeDto> GetDiagnosticRunAsync(string scenarioId, CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        return Task.FromResult(BuildScenario(scenarioId));
    }

    private static DiagnosticRunTransportEnvelopeDto BuildScenario(string scenarioId)
    {
        var id = scenarioId.ToLowerInvariant();
        if (id is not ("confirmed" or "dns-evidence-gap" or "collection-limitation" or "mixed-evidence" or "not-tested"))
            throw new ArgumentOutOfRangeException(nameof(scenarioId), "Unknown demonstration scenario.");
        var discrepancy = BuildDiscrepancy(id);
        var timestamp = new DateTimeOffset(2026, 1, 15, 9, 30, 0, TimeSpan.Zero);
        return new DiagnosticRunTransportEnvelopeDto
        {
            ExportedAtUtc = timestamp.AddSeconds(3),
            Payload = new DiagnosticRunDto
            {
                RunId = $"demo-{id}-0001", StartTimestamp = timestamp, EndTimestamp = timestamp.AddSeconds(3), DurationMilliseconds = 3000,
                HostDisplayName = "DEMO-WORKSTATION", IsDemonstrationData = true,
                DemonstrationNotice = "Demonstration data — no live diagnostic was executed.",
                LayerSummaries = BuildLayers(id), FirstMeaningfulDiscrepancy = discrepancy,
                Guidance = new GuidanceDto
                {
                    SuggestedLayerId = discrepancy?.LayerId, DisplayName = discrepancy?.DisplayName ?? "Application or service",
                    RecommendationType = discrepancy is null ? "CONDITIONAL_IF_ISSUE_PERSISTS" : "REVIEW_DEMONSTRATION_EVIDENCE",
                    Condition = "IF_REPORTED_ISSUE_PERSISTS", Reason = discrepancy?.Interpretation ?? "Only if a reported issue persisted after scoped positive evidence, continue with application or service diagnostics.",
                    EvidenceReferences = discrepancy?.EvidenceReferences ?? [], IsRequired = false
                },
                Safety = new SafetyDto
                {
                    SystemConfigurationChange = "None", CorrelationLayerAddsActiveProbe = false, UnderlyingDiagnosticRunGeneratedTraffic = false,
                    Risk = "None — static demonstration data only", Rollback = "Not applicable",
                    Notice = "Demonstration data — no live diagnostic was executed."
                },
                RawEvidence = BuildRawEvidence(timestamp)
            }
        };
    }

    private static DiscrepancyDto? BuildDiscrepancy(string scenario) => scenario switch
    {
        "dns-evidence-gap" => new() { Kind = "LINEAR_EVIDENCE_GAP", LayerId = "DNS", DisplayName = "DNS resolution", Interpretation = "The demonstration contains completed DNS tests without confirmed answers.", EvidenceReferences = ["demo-run/dns/snapshot/0005"] },
        "collection-limitation" => new() { Kind = "COLLECTION_BLOCKER", LayerId = "IP_CONFIGURATION", DisplayName = "Collection limitation", Interpretation = "Mock IP configuration evidence is unavailable; no cause is inferred.", EvidenceReferences = ["demo-run/ip_configuration/snapshot/0002"] },
        "mixed-evidence" => new() { Kind = "MIXED_CROSS_LAYER_EVIDENCE", DisplayName = "Mixed evidence review", Interpretation = "The demonstration preserves lower-layer nonconfirmation alongside higher-layer positive evidence.", EvidenceReferences = ["demo-run/gateway/snapshot/0003", "demo-run/external_connectivity/snapshot/0004"] },
        _ => null
    };

    private static IReadOnlyList<LayerSummaryDto> BuildLayers(string scenario)
    {
        var definitions = new[] { ("ADAPTER", "Adapter"), ("IP_CONFIGURATION", "IP Configuration"), ("GATEWAY", "Gateway"), ("EXTERNAL_CONNECTIVITY", "External Connectivity"), ("DNS", "DNS") };
        return definitions.Select((item, index) => BuildLayer(scenario, item.Item1, item.Item2, index)).ToArray();
    }

    private static LayerSummaryDto BuildLayer(string scenario, string layerId, string displayName, int index)
    {
        var evidenceState = "EVIDENCE_CONFIRMED"; var executionStatus = "COMPLETED";
        var summary = $"Sanitized demonstration evidence is available for {displayName.ToLowerInvariant()}.";
        IReadOnlyList<string> missing = []; IReadOnlyList<CollectionErrorDto> errors = [];
        if (scenario == "dns-evidence-gap" && layerId == "DNS") { evidenceState = "TESTED_NOT_CONFIRMED"; summary = "Mock DNS queries completed without a confirmed A record answer."; }
        else if (scenario == "collection-limitation" && layerId == "IP_CONFIGURATION")
        {
            evidenceState = "EVIDENCE_UNAVAILABLE"; executionStatus = "ERROR"; summary = "Mock collection error prevented IP configuration evaluation.";
            missing = ["IPv4 addresses", "Default route evidence"];
            errors = [new() { ErrorId = "DEMO_COLLECTION_ERROR", SourceModule = "network.ip-configuration-inspection", SourceOperation = "Mock collection", Impact = "BLOCKING", BlocksEvaluation = true, AffectedEvidence = missing, PreservedError = "Sanitized demonstration error." }];
        }
        else if (scenario == "mixed-evidence" && layerId == "GATEWAY") { evidenceState = "TESTED_NOT_CONFIRMED"; summary = "Mock gateway ICMP did not receive a reply; this does not prove the gateway is unavailable."; }
        else if (scenario == "mixed-evidence" && layerId == "DNS") { evidenceState = "FUTURE_STATUS_SAMPLE"; summary = "An unknown future status is preserved visibly without reinterpretation."; }
        else if (scenario == "not-tested" && index >= 2) { evidenceState = "NOT_TESTED"; executionStatus = "NOT_EXECUTED"; summary = "This active-probe layer was intentionally not executed in the demonstration."; }

        return new LayerSummaryDto
        {
            LayerId = layerId, DisplayName = displayName, EvidenceState = evidenceState, ExecutionStatus = executionStatus,
            DiagnosticAttentionLevel = evidenceState == "EVIDENCE_CONFIRMED" ? "NONE" : "REVIEW", Summary = summary,
            EvidenceItems = [$"Mock evidence item for {displayName}", $"Documentation address: 192.0.2.{index + 10}"], MissingEvidenceItems = missing,
            Interpretation = "This text is supplied by the mock structured DTO and is displayed without additional diagnostic inference.",
            WhatThisProves = ["The listed mock evidence exists in this demonstration scenario."],
            WhatThisDoesNotProve = ["It does not prove that a real network, Internet connection, gateway, or DNS service is healthy or unavailable."],
            NextHypotheses = ["If this were live evidence, compare the scoped result with the reported symptom before choosing another diagnostic test."],
            RawEvidenceReferences = [$"demo-run/{layerId.ToLowerInvariant()}/snapshot/{index + 1:0000}"], CollectionErrors = errors
        };
    }

    private static IReadOnlyList<RawEvidenceDto> BuildRawEvidence(DateTimeOffset timestamp)
    {
        var definitions = new[]
        {
            ("adapter", "Get-NetAdapter -IncludeHidden -ErrorAction Stop"),
            ("ip_configuration", "Get-NetIPConfiguration -Detailed -ErrorAction Stop"),
            ("gateway", "Test-Connection -ComputerName 192.0.2.1 -Count 3 -ErrorAction Stop"),
            ("external_connectivity", "TCP connect demonstration to 198.51.100.10:443 with 3000 ms timeout"),
            ("dns", "Resolve-DnsName -Name example.com -Type A -ErrorAction Stop")
        };
        return definitions.Select((definition, zeroBased) => new RawEvidenceDto
    {
        EvidenceReferenceId = $"demo-run/{definition.Item1}/snapshot/{zeroBased + 1:0000}", SourceModuleId = "network.demonstration", EvidenceKind = "sanitized-mock",
        Command = definition.Item2, CapturedTimestamp = timestamp.AddMilliseconds(zeroBased + 1),
        DisplaySnapshot = new() { Title = $"Sanitized mock evidence {zeroBased + 1}", SummaryFields = new Dictionary<string, string> { ["Address"] = $"203.0.113.{zeroBased + 1}" }, RawTextSnapshot = "Static demonstration output. No live system was queried and the displayed command was not executed." },
        SchemaId = "network-diagnostic-raw-evidence", SchemaVersion = "0.6.0", IsSerializable = true, ContainsRuntimeOnlyFields = false, PotentiallySensitive = false
    }).ToArray();
    }
}
