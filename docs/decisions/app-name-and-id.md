# App name and application ID

Date: 2026-12-27. Chosen by the owner.

**Question.** What are the final display name and the permanent application ID?

**Choice.**

| Item | Value |
|---|---|
| Display name | Scholion Reader |
| Application ID (Android `applicationId` and namespace, iOS bundle ID, Windows package identity name if packaged as MSIX) | `io.github.aelena.scholion` |

The display name lives in one constant and can still change before release. The ID must not change once a build is published.

**What was checked.**

- Format: the ID meets the Android rules (two or more segments, each starting with a letter, only letters, digits and underscores), has the reverse-DNS form Apple uses, and meets the MSIX rules (3 to 50 letters, digits, dots and dashes).
- Conflicts: App Store searches for the US and UK showed no app called Scholion. Google Play and the Microsoft Store were checked by web search only. Several small GitHub projects are called Scholion, which is why the display name adds "Reader". No trademark search was done.

**Unchanged.** The `scholion://` deep link scheme, the repository name, and the "Scholion" wordmark in the library design.
