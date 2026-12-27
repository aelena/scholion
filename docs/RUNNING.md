# Running this with Claude Code

## Set up once
1. Create a **public** GitHub repository and push these files to `main`. Public matters: standard Windows and macOS runners are then free with no minute limit.
2. At claude.ai/code, connect GitHub and create a cloud environment. Network access: Limited, "Allow package managers" on, and `dl.google.com` under Allowed domains. Paste in `scripts/cloud-setup.sh` as the setup script.
3. Before the OneDrive spike, register a free app in Microsoft Entra: public client, personal Microsoft accounts allowed, no secret. Give Claude only the client ID.

## Step 1: a single cloud session for M0

> Read CLAUDE.md and everything in docs/. Carry out Milestone 0 only. Prepare each spike so I can run it on my Windows PC (with pen) and my iPad, with short instructions for what to try and report. Leave a decision open until I have reported back. Open one PR for the foundations and one per spike. Stop when M0 is ready for my review.

## Step 2: a Project from M1 on
Create the Project at claude.ai/code with this repository, then paste this under Project settings > General > Project instructions:

> Build the app described in docs/SPEC.md, following CLAUDE.md, docs/DESIGN.md and docs/MILESTONES.md.
> - Work only on the milestone I name. Do not start the next one until I say so.
> - At the start of a milestone, propose a split into threads that touch different folders, and merge shared interfaces and migrations first.
> - Run at most three threads at once.
> - One draft PR per thread, branched from main. Run analyze and tests before calling it done.
> - UI changes include golden images in both themes.
> - List anything needing real hardware under "Check by hand".
> - Ask me before changing the synced file format, adding a paid service, or departing from DESIGN.md.

Start with: *Begin Milestone 1. Show me the thread split first.*

## Installing on the iPad for free
1. Download the unsigned `.ipa` from the GitHub Actions run.
2. On the Windows PC, install it with Sideloadly or AltStore, signing in with an Apple ID. These are third-party tools, so a separate Apple ID is the cautious choice.
3. On the iPad, trust the certificate under Settings > General > VPN & Device Management.

A free Apple ID signs the app for 7 days. Refresh it with the same Apple ID and do not delete the app, or its local data goes too. Until OneDrive sync exists (M3), treat notes on the iPad as test data.

## What the cloud cannot do
Cloud sessions run on Linux. They can test the code and build the Android app. Windows and iPad builds come from GitHub Actions, and pen feel, reading comfort and real OneDrive sign-in need your devices. For a task that needs the PC, ask the Project to run that thread on your computer.
