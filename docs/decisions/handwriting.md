# Reading handwriting

The user asked for handwriting to be recognised, if possible. The spec does not mention it.

- **On Windows, the recogniser of the system reads it** (`Windows.UI.Input.Inking`), through a small channel in `windows/runner/handwriting.cpp`. It adds no dependency and sends nothing anywhere by our doing. It knows the languages whose handwriting the user has installed under Settings, Time & language.
- **Not on Android and iPad.** The usual choice there, Google's ML Kit, is not open source, which rule 8 excludes.
- **A first step to try it by hand:** pressed ink has `copy text`, which copies the words and shows what they were read as. The word is missing where nothing can read.
- **Nothing is stored yet.** If the words prove good enough, they can go into a search index on the device. Writing them into the synced annotation would change what other devices read, so that needs a decision first.

Two traps in the recogniser, both found by the test in the running Windows app:

- On the thread of the window, reading never returned and froze the app. It runs on a background thread.
- Windows still uses the recogniser just after it has handed over the words. It crashed the app when it had been released, and lost the next reading when that shared it. Every reading has its own, which is released some seconds after the answer.

To check on a real PC: that it works without a network connection, and how well it reads the user's own hand.
