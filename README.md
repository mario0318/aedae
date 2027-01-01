# aeDae

aeDae is a Windows 11 personal authenticator from M318 (formerly R3 Labs). It is in development and is not a working authenticator: it cannot create, store or use a passkey, and there is no release to install.

## What works today

| Part | Where | State |
| --- | --- | --- |
| COM plugin skeleton | `src/PluginAuthenticator/` | Loads and unloads. Registration and every credential operation are refused. |
| Vault store | `src/Vault/VaultStore.*` | Done, tested with made-up records only. |
| Key protection | `src/Vault/KeyProtection.*` | Done with Windows DPAPI, tested with random buffers only. It has never held a real key. |
| Management app | `src/App.UI/` | This PC and Identity Health screens, showing sample data only. |
| Developer package | `packaging/` | Unsigned MSIX of the bootstrap status app, for development only. |
| Public website | `web/` | Static site for the five aeDae domains, with temporary previews on Cloudflare Pages. |
| Experiments | `experiments/` | A localhost passkey demo and a signature lab. Neither is part of the authenticator. |

## What is blocked

Plugin registration, Windows Hello, creating passkeys and signing in are all paused. The public Windows headers do not define exactly which bytes Windows signs when it sends the plugin a request, so the plugin cannot safely check who is asking. That question is with Microsoft. Do not start this work until T-019 and T-015 in `tasks.md` allow it.

## Build and test

You need Windows with:

- Visual Studio 2022 Build Tools with the C++ workload (v143 toolset)
- Windows SDK 10.0.26100.0, build 10.0.26100.7705. Other builds of that version can have different headers, which the build refuses.
- Network access, because each build downloads the NuGet packages pinned in `build/AeDaeManagementApp.packages.lock.json`

```powershell
.\scripts\build.ps1 -Configuration Debug
```

The script checks the SDK headers and build files, builds everything, checks what the compiler really opened, then runs the native tests. It deletes `obj/` and `artifacts/nuget/` first.

`scripts/package.ps1` builds the unsigned developer package and also needs `MakeAppx.exe` 10.0.26100.7175 or later. For the website and experiments, see [web/README.md](web/README.md) and the README in each `experiments/` folder.

## Rules for changes

- Read `security.md` first, then `functional.md`, `architecture.md` and `tasks.md`. `AGENTS.md` sets the rules for AI agents.
- `tasks.md` is the current status. If this page disagrees with it, trust `tasks.md`.
- The SDK contract files listed in `AGENTS.md` change only through a pull request the code owner approves. Several build files are pinned by hash in one of them, so editing those needs the same approval.
- Never put real credentials or keys in tests.
