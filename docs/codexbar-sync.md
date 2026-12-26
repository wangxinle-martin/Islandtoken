# CodexBar synchronization

The collector targets [CodexBar v0.88.3](https://github.com/steipete/CodexBar/releases/tag/v0.88.3) (2026-12-24).
Added Meshy, Higgsfield, Google AI Ultra and Proton Lumo since v0.87.0. Cursor now displays as Grok Build while retaining the cursor ID.

- CLI source selection now uses `auto`, letting CodexBar select available authentication/fallback strategies instead of forcing OAuth.
- Direct Codex parsing follows `CodexAdditionalRateLimitMapper`: Spark session/weekly lanes retain stable IDs, other named limits prefer primary and fall back to secondary, duplicate IDs are omitted and nonpositive reset timestamps remain unknown.
- `RateWindow.nextRegenPercent` survives parsing/cache and is displayed as the percentage after the next recovery. Unknown/synthetic usage is still not rendered as real quota.
- Compared the reused popup components with upstream: UsageProgressBar remains equivalent to
  the current Canvas renderer; MetricRow now carries upstream's optional help text and
  MenuHighlightStyle includes its current accent semantic. New upstream throughput, account,
  credit and billing sections are not copied because they require CodexBarCore services that
  IsLandToken intentionally does not embed.
- Existing custom island layout, multiple-provider popup and reset display preferences are retained.
- CodexBar 0.60.2-0.60.5 adds resilient Codex/Claude cost history, last-known usage
  retention during transient failures, current Antigravity structured-report fallback,
  Cursor Enterprise budgets, Kimi ratio-pool quotas, Copilot seat credits and OpenCode
  Monthly selection. IsLandToken receives these collector fixes through the pinned CLI.
- Provider IDs and display names match [CodexBar v0.88.3](https://github.com/steipete/CodexBar/blob/v0.88.3/docs/provider-ids.md).
  The 116 [upstream template SVGs](https://github.com/steipete/CodexBar/tree/v0.88.3/Sources/CodexBar/Resources)
  cover all 120 providers using the upstream icon aliases for OpenAI, Azure OpenAI, Alibaba Token Plan,
  and Moonshot. Provider defaults use the same branding colors as CodexBar, with saved local overrides taking precedence.
- Provider connection controls in IsLandToken use the collector's capability list and shared config.
  They support source selection, supported API keys, browser or manual cookies, and Copilot device
  sign-in. Provider-specific billing settings and saved account management stay with the collector.
- CodexBar v0.88.3 `usage.providerCost.balance` is carried into IsLandToken for monetary prepaid
  balances, independently of spend, budget limits, and quota percentages. Codex credit-denominated
  balances use the same source as a fallback when the CLI's top-level credits are missing.

The bundled collector is pinned to CodexBar CLI **0.88.3**. Run `script/update_codexbar_cli.sh` after building a
clean app to install the SHA-256-pinned Apple Silicon CLI and its resource bundle.
The normal build preserves installed helpers.

Validation: parser fixtures, cache round trip, existing store/popup regression suites, app build, CLI version and artifact checksum. Live provider account access is not part of this validation. This is a targeted compatibility update, not a port of all upstream billing/account-management features.

IsLandToken bundles CLI **0.88.3** with the upstream Qoder plugin for `qoder.com` and `qoder.com.cn`.
For manual cookies, use a Qoder CN request capture that includes the China URL or Host header.
