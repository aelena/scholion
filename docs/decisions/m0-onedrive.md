# M0: OneDrive

**Status: pending.** Needs the owner's client ID and personal account. Steps are in [spikes/risk_checks](../../spikes/risk_checks/README.md).

**Question.** Under the app-folder permission, do change queries and a 100 MB resumable upload work on a personal account?

**Tried, 2026-12-27.** A test page that signs in, asks for changes in three ways, writes a small file, overwrites it with a current and an old etag, uploads 100 MB with a pause and resume half way, compares the download and deletes its files. It has only run against a stand-in server, which proves the test code and nothing about OneDrive.

**What Microsoft's pages say** (read 2026-12-27)

- [Change queries](https://learn.microsoft.com/en-us/graph/api/driveitem-delta?view=graph-rest-1.0) list `Files.Read` and wider for personal accounts, not the app-folder permission. The only documented address is the whole drive.
- [Upload sessions](https://learn.microsoft.com/en-us/graph/api/driveitem-createuploadsession) list `Files.ReadWrite` and wider, also not the app-folder permission.
- A developer [reported](https://learn.microsoft.com/en-us/answers/questions/6085118/personal-onedrive-createuploadsession-returns-http) on 27 November 2026 that opening an upload session under the app-folder permission returned HTTP 400. The cause was not established.
- **New risk.** Since August 2026 several developers [report](https://learn.microsoft.com/en-us/answers/questions/5983388/personal-onedrive-newly-consented-apps-get-403-acc) that apps newly granted only the app-folder permission get HTTP 403, "Database Is Read Only", on every call. Granting `Files.ReadWrite` once cured it for the first reporter, and the app folder then kept working with the narrow permission. Microsoft had not answered in the copy we read.

That last report is why the steps include a second and third run.

**How to decide**

| Result | Choice |
|---|---|
| Everything works with the app-folder permission | `Files.ReadWrite.AppFolder` |
| It works only after `Files.ReadWrite` was granted once | The owner chooses: ask every user for the wider permission once, or use it throughout |
| Change queries fail, uploads work | App folder, and list files with etags instead. The provider interface already allows this |
| Large uploads fail | `Files.ReadWrite` in a folder the user picks |

The test signs in with a code typed in the browser, because that needs no redirect address. The real app will use the browser redirect from the spec, which M3 must test.

**Choice.** Open until the owner has run it.
