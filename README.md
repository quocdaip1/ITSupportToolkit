# IT Support Toolkit

The toolkit currently contains six validated network diagnostic milestones:

- **V0.1 Network Adapter Inspection**
- **V0.2 IP Configuration Inspection**
- **V0.3 Gateway Reachability Inspection**
- **V0.4 External Connectivity Inspection**
- **V0.5 DNS Inspection**
- **V0.6 Network Diagnostic Correlation & Summary**

**Validation status:** Validated on a real Windows machine. The regression suite includes the observed Bluetooth Personal Area Network (PAN) adapter behavior.

## What it checks

The feature uses this exact Windows PowerShell command:

```powershell
Get-NetAdapter -IncludeHidden -ErrorAction Stop
```

It displays adapter identity and link-state information, separates adapters into four evidence-based categories, gives a short interpretation for physical adapters, and preserves the raw command output.

`Status = Up` only describes the adapter at the interface/link level. It does not verify valid IP configuration, DHCP success, gateway reachability, DNS resolution, or Internet connectivity.

## Safety

- System change: None
- Risk: Read only
- Admin required: Normally no
- Rollback: Not applicable

No repair, reset, IP, DHCP, gateway, DNS, or Internet diagnostic command is included in V0.1.

## V0.2 IP Configuration Inspection

**Validation status:** Validated on a real Windows machine. Raw CIM evidence explicitly displays both `Index` and `InterfaceIndex`; correlation continues to use `InterfaceIndex`.

V0.2 inspects IPv4 configuration for connected physical Ethernet and Wi-Fi adapters. It correlates PowerShell and CIM records by `InterfaceIndex`, preserves every IPv4 address and default route, derives a learning-friendly subnet mask from `PrefixLength`, and reports DHCP server and lease evidence when Windows provides it.

It does not test gateway reachability, DNS resolution, local connectivity, or Internet connectivity. Configured does not mean reachable, and valid format does not mean correct network configuration.

Run V0.2 from the repository root:

```powershell
.\src\IPConfigurationInspection\Start-IPConfigurationInspection.ps1
```

Run the V0.2 unit tests:

```powershell
.\tests\IPConfigurationInspection.Tests.ps1
```

## V0.3 Gateway Reachability Inspection

**Validation status:** Validated on a real Windows machine with a single on-link Wi-Fi gateway, 3/3 successful ICMP replies, 0% observed loss, and a matching `Reachable` neighbor classified as `RECENTLY_CONFIRMED`.

V0.3 reuses connected physical adapters and usable IPv4 default gateways from V0.1/V0.2. It sends three ICMP Echo requests per unique gateway target, collects IPv4 neighbor evidence, and explains the result without treating failed ICMP as proof that a gateway is down.

The feature compares each gateway with every IPv4 subnet assigned to its interface. It reports an on-link candidate, off-subnet candidate, or an ambiguous relationship before drawing any Layer 2 troubleshooting hypothesis.

`Test-Connection` is not directly bound to `InterfaceIndex`; Windows routing selects the sending interface. Success confirms an ICMP response at that moment, not complete network health. V0.3 does not test services beyond the configured gateway and performs no repair action.

Run V0.3:

```powershell
.\src\GatewayReachabilityInspection\Start-GatewayReachabilityInspection.ps1
```

Run the V0.3 unit tests:

```powershell
.\tests\GatewayReachabilityInspection.Tests.ps1
```

## V0.4 External Connectivity Inspection

**Validation status:** Validated on a real Windows machine. Validation confirmed one configured gateway with `GATEWAY_ICMP_CONFIRMED`, an off-link IPv4 target, 3/3 ICMP replies with 0% observed loss, and `TCP_CONNECTED` on port 443 using the `System.Net.IPAddress` overload of `TcpClient.BeginConnect` with a 3000 ms timeout.

V0.4 accepts only operator-configured literal IPv4 targets. It compares each target with every valid subnet on connected physical adapters, then probes only targets classified as `OFF_LINK_TARGET`. Private off-link enterprise addresses are allowed. On-link, ambiguous, disabled, and invalid targets receive no external probe.

The feature can send up to three ICMP Echo requests and one TCP connection attempt per configured port. Windows routing selects the path; V0.4 does not determine which interface, route, or gateway carried the traffic. Results are destination-, protocol-, port-, and time-specific.

The validated interpretation preserved ICMP and TCP evidence without making DNS, TLS, HTTP, application-health, complete connectivity-health, or route-attribution claims. Validation also confirmed that no active configuration results in no external probes.

Copy the disabled example configuration, replace its documentation address with an approved target, and explicitly enable it. The supplied example never probes by default.

Run V0.4:

```powershell
.\src\ExternalConnectivityInspection\Start-ExternalConnectivityInspection.ps1 `
    -ConfigurationPath .\config\external-connectivity-targets.json
```

Run the V0.4 unit tests:

```powershell
.\tests\ExternalConnectivityInspection.Tests.ps1
```

### V0.4 validation history

- PowerShell 5.1 integration behavior must be regression-tested at collection and data-contract boundaries, especially where zero, one, or many objects can change pipeline shape.
- Initial V0.4 real-machine validation found a configuration-schema mismatch: the approved JSON used `IPAddress` and `Description`, while the loader incorrectly read `Address` and `Name`.
- The mismatch was corrected at the configuration trust boundary. Regression coverage now loads the exact production JSON shape, verifies `System.Net.IPAddress` parsing, preserves `Description`, and confirms that a valid enabled target reaches the entrypoint's active-configuration path.

## V0.5 DNS Inspection

**Validation status:** VALIDATED on Windows PowerShell 5.1 (`5.1.19041.6456`).

V0.5 inventories configured IPv4 DNS servers per interface and, only when an operator supplies an enabled query, collects default Windows resolver and direct configured-server evidence. It preserves raw records, final A-address sets, directed CNAME edges, TTL metadata, and errors as independent evidence.

The default resolver always runs before direct queries. Queries are sequential, so earlier queries may naturally affect runtime DNS cache/state. Windows networking selects the path; V0.5 does not identify the interface, route, or gateway that carried a query.

The supplied example is disabled. Copy it to `config\dns-inspection-queries.json`, enter an approved query, and explicitly enable it before use.

### V0.5 validation evidence

- IPv4 DNS inventory and `ACTIVE_CONTEXT` / `CONTEXT_ONLY` classification were validated.
- Default Windows resolver and direct configured-DNS-server success paths were validated.
- Default-before-direct probe ordering was validated.
- Final A-address set normalization was validated with reversed raw answer order.
- TTL comparison was validated independently from final-address comparison.
- The initial empty-allowlist fallback to `DNS_QUERY_ERROR` was validated.
- A real structured DNS name-error fixture was captured and its exact `FullyQualifiedErrorId` mapping was validated on the real machine.

Verified structured mapping:

```text
DNS_ERROR_RCODE_NAME_ERROR,Microsoft.DnsClient.Commands.ResolveDnsName
-> DNS_NAME_ERROR
```

Validated error-path result:

```text
QueryExecution: ERROR
ResponseClassification: DNS_NAME_ERROR
FinalAddressStatus: NOT_AVAILABLE
```

No verified SERVFAIL, REFUSED, or TIMEOUT mappings exist yet. Every other structured DNS error identifier continues to fall back to `DNS_QUERY_ERROR`; message text is not used for semantic classification.

Validated regression baseline:

| Module | Passed |
|---|---:|
| V0.1 | 33/33 |
| V0.2 | 76/76 |
| V0.3 | 90/90 |
| V0.4 | 132/132 |
| V0.5 | 142/142 |
| **Total** | **473/473** |

PowerShell syntax validation: **45/45**.

## V0.6 Network Diagnostic Correlation & Summary

**Validation status:** **V0.6 — VALIDATED** on a real Windows machine.

V0.6 executes the validated V0.1–V0.5 structured workflows in one diagnostic run and correlates their evidence without parsing console text. It keeps diagnostic `EvidenceState` separate from module `ExecutionStatus`, preserves mixed higher/lower-layer evidence, and identifies a troubleshooting focus without claiming root cause or a global network condition.

The correlation layer adds no active probe. The underlying V0.3–V0.5 workflows may generate their validated ICMP, TCP, or DNS traffic when their targets and queries are eligible. V0.6 reports those traffic-generating modules separately.

V0.6 accepts references to the existing V0.4 and V0.5 configuration files; it does not duplicate their JSON contracts. Its default console view is compact. Use `-VerboseEvidence` to show structured evidence, limitations, hypotheses, and stable raw-evidence reference IDs.

### V0.6 real-machine validation evidence

Run A validated the complete success path:

- Adapter: `EVIDENCE_CONFIRMED` / `COMPLETED`
- IP Configuration: `EVIDENCE_CONFIRMED` / `COMPLETED`
- Gateway: `EVIDENCE_CONFIRMED` / `COMPLETED`
- External Connectivity: `EVIDENCE_CONFIRMED` / `COMPLETED`
- DNS: `EVIDENCE_CONFIRMED` / `COMPLETED`
- Correlation: `NONE_OBSERVED`
- Conditional application/service guidance was validated.
- Gateway, external-connectivity, and DNS orchestration deduplication was validated.
- Safety traffic representation was validated.

Run B validated a DNS evidence gap without misattributing the cause:

- Adapter, IP Configuration, Gateway, and External Connectivity evidence remained confirmed.
- DNS reported `TESTED_NOT_CONFIRMED` / `COMPLETED`.
- Both `DEFAULT_RESOLVER` and `DIRECT_CONFIGURED_SERVER` returned structured `DNS_NAME_ERROR` evidence.
- Both DNS paths preserved `FinalAddressStatus = NOT_AVAILABLE`.
- Correlation reported `LINEAR_EVIDENCE_GAP` at the DNS layer and suggested reviewing DNS resolution.
- No false network, gateway, or Internet root-cause claim was made.
- DNS `WhatThisProves` and `WhatThisDoesNotProve` semantics were validated against the structured evidence.

Validated regression baseline after real-machine validation:

| Module | Passed |
|---|---:|
| V0.1 | 33/33 |
| V0.2 | 76/76 |
| V0.3 | 90/90 |
| V0.4 | 132/132 |
| V0.5 | 142/142 |
| V0.6 | 101/101 |
| **Total** | **574/574** |

PowerShell syntax validation: **68/68**.

Run V0.6:

```powershell
.\src\NetworkDiagnosticSummary\Start-NetworkDiagnosticSummary.ps1 `
    -ExternalConnectivityConfigurationPath .\config\external-connectivity-targets.json `
    -DNSInspectionConfigurationPath .\config\dns-inspection-queries.json
```

Run the V0.6 tests:

```powershell
.\tests\NetworkDiagnosticSummary.Tests.ps1
```

Run V0.5:

```powershell
.\src\DNSInspection\Start-DNSInspection.ps1 `
    -ConfigurationPath .\config\dns-inspection-queries.json
```

Run the V0.5 tests:

```powershell
.\tests\DNSInspection.Tests.ps1
```

## Run the feature

From the repository root in Windows PowerShell:

```powershell
.\src\NetworkAdapterInspection\Start-NetworkAdapterInspection.ps1
```

If the current PowerShell execution policy does not allow local scripts, follow your organization's approved script execution policy. Do not weaken security controls solely to run this toolkit.

## Run the tests

The tests use built-in PowerShell features and do not require Pester:

```powershell
.\tests\NetworkAdapterInspection.Tests.ps1
```

The tests use simulated adapter objects. They do not inspect or modify the computer's actual network configuration.

## Validated milestone freeze

V0.1–V0.6 are validated milestones. Modify them only for proven bugs, regressions, shared-function defects, or newly captured and approved structured fixtures.
