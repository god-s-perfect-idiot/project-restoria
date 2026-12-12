# Bridge

The conversion library is source under `bridge/silverlight/`. Each converted app gets its own copy in `Bridge/`. There is no NuGet package and no Android runtime.

Apps may call only these types:

| Type | Role |
| --- | --- |
| `Restoria.Bridge.BridgeInfo` | Version string of this surface |
| `Restoria.Bridge.Http` | `GetStringAsync`, `PostStringAsync` through `WebClient` |
| `Restoria.Bridge.LocalStore` | `Get` / `Set` strings in `IsolatedStorageSettings` |

Add a type when roadmap phase 6 is current and a coverage row names the missing call. A conversion that needs anything else stops with verdict `blocked-phase` or `not-a-fit`.

`Http` uses the phone's `WebClient` stack. Phase 2 is the first time that stack is judged on the Lumia 950. Do not add a second TLS client before that device result exists.
