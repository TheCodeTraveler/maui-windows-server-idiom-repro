# MAUI Windows: `DeviceInfo.Idiom` is `Unknown` on Windows Server

On Windows Server, `AnalyticsInfo.VersionInfo.DeviceFamily` is `Windows.Server`. `DeviceInfo.windows.cs` has no case for it, so `DeviceInfo.Idiom` returns `DeviceIdiom.Unknown` instead of `Desktop`. `OnIdiom` then skips its `Desktop` value, and `EntryHandler` delays password obfuscation (`IsObfuscationDelayed = Idiom != Desktop`).

## Reproduce locally (Windows)

Prerequisites: PowerShell 7 (`pwsh`), .NET SDK 11.0.100 (`global.json`), MAUI Windows workload (`dotnet workload install maui-windows`). The bug only shows on a Windows Server machine.

```powershell
./eng/repro.ps1 -Leg bug       # on Windows Server
./eng/repro.ps1 -Leg control   # on Windows 11 (add -RuntimeIdentifier win-arm64 on ARM)
./eng/repro.ps1 -Leg workaround # on Windows Server
```

## Observed vs expected

| Check | Windows Server (observed) | Expected |
| --- | --- | --- |
| `AnalyticsInfo.VersionInfo.DeviceFamily` | `Windows.Server` | known family |
| `DeviceInfo.Idiom` | `Unknown` | `Desktop` |
| `OnIdiom<string> { Desktop = "Desktop", Default = "Default" }` | `Default` | `Desktop` |
| password `Entry` `MauiPasswordTextBox.IsObfuscationDelayed` | `true` | `false` |

## Versions

- Microsoft.Maui.Controls 11.0.10, `net11.0-windows10.0.19041.0`, unpackaged, self-contained
- .NET SDK 11.0.100 (`global.json`)
- Runner OS and resolved Windows App SDK: `results/*/versions.txt`

## Jobs

`.github/workflows/repro.yml` runs four jobs. The app tests itself on first page load (`Loaded`), writes `results.json`, prints a `REPRO-RESULT` line and exits. `eng/assert-results.ps1` compares it with `eng/expected.json`. A missing `results.json`, an app error or a wrong value fails the job, so nothing passes vacuously. Each job's summary has an expected-vs-observed table.

| Job | Runner | What changes | Expected |
| --- | --- | --- | --- |
| `bug` | `windows-2025` (Windows Server 2025) | none | `Windows.Server`, `Unknown`, `Default`, `true` |
| `bug` | `windows-2022` (Windows Server 2022) | none | same as above |
| `control` | `windows-11-arm` (Windows 11 client) | the OS SKU, and the CPU architecture (`win-arm64`) | `Windows.Desktop`, `Desktop`, `Desktop`, `false` |
| `workaround` | `windows-2025` | user code sets `IsObfuscationDelayed = false` | `Unknown` and `Default` stay; delayed is `false` |

The control also changes the CPU architecture and RID (`win-arm64`), because GitHub has no x64 client Windows runner. That can't change the result: `Idiom` comes only from the `DeviceFamily` string, which every job records and asserts. Each job also asserts the registry `InstallationType` (`Server` or `Client`), because `ProductName` still says "Windows 10" on Windows 11.

The workaround job only removes the Entry symptom. `Idiom` stays `Unknown` and `OnIdiom` still returns `Default`. Since MAUI 11.0.0, an app can register its own `IDeviceInfo` in DI to change `Idiom` (see the issue), but the real fix is in MAUI.

The workflow is green only when both bug jobs show the bug and the control and workaround jobs are clean.

CI: [run 47393185948](https://github.com/TheCodeTraveler/maui-windows-server-idiom-repro/actions/runs/47393185948)
Upstream issue: [dotnet/maui#41299](https://github.com/dotnet/maui/issues/41299)

## Root cause and recommended fix

`src/Essentials/src/DeviceInfo/DeviceInfo.windows.cs` (lines 67-86, identical in 11.0.10 and main) switches on `DeviceFamily` and handles only `Windows.Mobile`, `Windows.Universal`, `Windows.Desktop`, `Windows.Xbox`, `Windows.Team` and `Windows.IoT`. Anything else, `Windows.Server` included, hits `default: Unknown`.

Fix: add `case "Windows.Server":` next to `case "Windows.Desktop":` so the tablet-mode check still applies.
