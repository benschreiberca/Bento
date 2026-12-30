# BentoPower implementation plan

Goal — Give Intel Monterey and newer Mac owners a live dashboard, plus local Linux controls for use as a server. See [requirements](../../BentoPower.md). The Mac app uses SwiftUI, IOKit and the suite's local agent transport. The Linux companion reads the kernel power supply interface and provides reversible, explicit configuration. No device identifiers or readings belong in the repository.

## Checks and tasks

- [x] Test profile eligibility, missing readings, temperature, high charge, sleep release and bounded history in Suite/Tests/BentoPowerTests.swift. Implement the policy and local readings in Suite/BentoPower. Use a temporary assertion on AC only. Read system health separately from current charge.
- [x] Test the command-line companion on fake batteries, unsupported thresholds, partial failures and existing lid settings. Implement read-only status, verified threshold apply/restore and a separate, opt-in systemd lid override in Linux/bentopower.py.
- [x] Build the Mac app and its read-only MCP bridge for x86_64 and arm64 with macOS 12 as the deployment target. Check signatures, minimum target, MCP access off and native rendering. Make a transferable archive with instructions. Leave the installed 2.0 release intact.
- [x] Check user-facing claims against the tests and identify hardware-dependent actions that still need a target machine.
