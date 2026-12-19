# Teros flashing on the built-in HDMI port: root cause, experiment plan and fallbacks (M1 Pro, macOS 27.2.1)

> **Erratum (checked in the kernel log after this synthesis):** the 22:31–00:30 Samsung session was on Port-USB-C@3 (DisplayPort over USB‑C) via DCPEXT0, not on the HDMI port; DCPEXT numbering is assigned dynamically. See [REPORTE.md §4](REPORTE.md). Also, 720p50 measured 35–36/min over its full window (39 was the first reading only).

**Current state, measured read-only at 02:26:** the loop is still running. In the last 2 minutes there were 65 `RxStatus=0x08 REAUTH_REQ` events on DCPEXT0, about 32 per minute. The Teros (it reports itself as "HDMI") is set to 1280x720, and the Samsung S34CG50 is at 3440x1440 on USB-C. The checklist file the parent already wrote is at `CHECKLIST.md`, and the evidence files are in `evidence/`.

## Corrections to the task brief

These were confirmed against the local logs and ioreg:

1. **The Samsung ran about 2 hours on HDMI, not 3+.** DCPEXT0 had it from 22:31:09 to 00:30:07, with 0 reauth requests and 2 successful authentications.
2. **The Samsung did not use the same HDCP path.** It authenticated through `DCPDP13Service`, a non-repeater path: states 105→108→112→114→116, with no READY step. The Teros goes through `AppleDCPMCDP29XX` in repeater mode: states 105→108→H'→112→117, then READY, then ReceiverIDList, then 120→114→116. So the clean Samsung session does not prove that the converter's repeater path works.
3. **colorID 74 is YCbCr 4:4:4 Limited (BT.709), not RGB.** colorID 71 is RGB Full. The reauth rate was the same under both, about 35 per minute.
4. **The EDID hex in the brief is corrupted.** The real EDID read from ioreg and over I2C is valid: its preferred mode is 1600x900 at 59.67 Hz (97.25 MHz), and the 720p timings are in the CTA extension. There is an HDMI 1.x data block but no HDMI 2.0 block, so the monitor has no SCDC or Character Error Detection. The real EDID is saved in `evidence/teros-edid.hex`.
5. **The ultrawide is not a factor.** With the Teros as the only external display (01:39:06–01:43:10), there were 124 reauth requests in 4.07 minutes, about 30 per minute. The impression that it "lasts longer without the ultrawide" is not supported by the logs.
6. **One-minute mode tests can't tell modes apart.** After some plug-ins there are random quiet windows (31 s, 213 s, 348 s). The 5-per-minute reading was one of those windows; the resolution had nothing to do with it.

## 1. Most likely root cause

**HDCP authentication between the built-in HDMI converter and the Teros fails over and over, and macOS keeps retrying.**

- The built-in HDMI port is driven by a Kinetic/MegaChips MCDP2920 chip. It converts DisplayPort to HDMI and acts as an HDCP 1.4/2.2 repeater.
- macOS turns HDCP on by itself for every external display, even when nothing protected is playing. You can't switch it off.
- The Mac authenticates to the converter. The converter then fails its own authentication with the Teros, raises REAUTH_REQ and interrupts the Mac.
- The Mac aborts and retries about every 1.83 seconds, which is roughly 33–36 tries per minute. About 1.63 s of each cycle is the Mac's own wait between attempts.
- Each failed cycle most likely shows up on screen as the white flashes, the white band and the garbage frames. Now and then the link drops completely (a full HPD unplug/replug, every 4–13 minutes), and that is the full blackout.

**Confidence:** medium-high that the failing hop is converter→Teros. Medium on *which* part is at fault there:
- the Teros's HDCP firmware (most likely),
- the HDMI cable or the monitor's connector (the DDC wires that carry HDCP messages), or
- an incompatibility between the converter's repeater mode and this particular monitor.

**What is proven**

- The kernel logs it as `AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ RxStatus=0x08 REAUTH_REQ`.
- That register is the DisplayPort HDCP 2.2 status register. Per the spec ("HDCP on DisplayPort" Rev 2.2), bit 3 means "the upstream side of the HDCP Repeater has transitioned into an unauthenticated state". Bit 4, link-integrity failure, is never set, so the Mac-to-converter hop keeps sync. `checkLinkGated` also reports `link[0]Stable=YES` every time.
- The dominant failure (Type A, 393 of 459 events over 26 hours, and 498 of 498 in the latest 15-minute window) happens at state 117. The REAUTH_REQ arrives 50–90 ms after the session-key step, before READY. The debug registers read `HDCP_AUTH_ERROR_CAUSE=0x10, HDCP22_ON_HDMI_FAILURE_CAUSE=0x00`. So the converter's authentication with the Teros never completes.
- There is a rarer second failure (Type B, 54 events): an authenticated session drops after a median of about 5 s, with registers `0x10/0x02`.
- The HDCP request comes from the kernel, not an app. `updateCPConfiguration cpTypesMask=0x1 hdcp.protocolMask=0x3` and `Processed CPDesired<1>` appear on every cycle, and the loop started before Widevine or BetterDisplay was running.
- The Mac never falls back to HDCP 1.x. The HDCP1 controller only ever aborts or shuts down.
- The two status codes are Apple's own IOKit values, not messages from the monitor: `0xe00002eb` is kIOReturnAborted and `0xe00002c1` is kIOReturnNotPrivileged.
- The ~2 s retry rate is what the spec requires: retry every 2 s or less while the display stays connected.

**What is assumed (not proven)**

- What the vendor debug registers mean (0x10, 0x02, 0x01, 0x08). There is no public documentation.
- Whether the converter talks to the Teros in HDCP 1.4 or 2.2.
- That the flashes and white band are caused by the reauth cycles. The likely mechanism is that the converter mutes the output or sends a flat image when it can't pass content, which its datasheet describes, plus the periodic link drops. The user can confirm this by watching whether the flashes stop during a known authenticated quiet window.

**Sources actually read:**
- HDCP on DisplayPort Rev 2.2: https://www.digital-cp.com/sites/default/files/specifications/HDCP%20on%20DisplayPort%20Specification%20Rev2_2.pdf
- HDCP on HDMI Rev 2.2: https://www.digital-cp.com/sites/default/files/specifications/HDCP%20on%20HDMI%20Specification%20Rev2_2_Final1.pdf
- MCDP2900 datasheet: https://media.digikey.com/pdf/data%20sheets/megachips%20pdfs/mcdp2900_ds.pdf
- iFixit chip ID (MCDP2920 in this Mac): https://www.ifixit.com/Guide/MacBook+Pro+14-Inch+2021+Chip+ID/145718
- AppleDCPMCDP29XX is the built-in HDMI class: https://github.com/aurora-silicon/linux/pull/2853
- BetterDisplay maintainer, "no software way to disable HDCP; negotiation is done by the DCP": https://github.com/waydabber/BetterDisplay/discussions/2392
- Same CPDesired/AuthClose ~2 s loop on a Mac mini M4, stopped by a powered HDMI splitter (1 event in 240 s): https://github.com/sipeed/NanoKVM/issues/822
- Similar macOS 27.2.1 loop with `0xe00002c1`, fixed by pulling the monitor's power cord (USB-C, different failure stage, so an analogue): https://note.com/relearningsquare/n/n9025b5a90b7b

## 2. Experiment plan (safe, reversible, no SIP changes)

**How to measure every step.** The `(DCPEXT0)` tag is not part of the message text, so grep for it. In zsh, call `/usr/bin/log` because `log` can be shadowed by a shell function.

```
/usr/bin/log show --last 2m --style compact --predicate 'process == "kernel" AND eventMessage CONTAINS "handleHDCP2IRQ"' | grep '(DCPEXT0)' | grep -c 'RxStatus=0x08'     # ÷2 = reauth/min
/usr/bin/log show --last 2m --style compact --predicate 'process == "kernel" AND eventMessage CONTAINS "authenticated=1"' | grep -c '(DCPEXT0)'
```

- **Baseline:** about 30–36 per minute (65 per 2 minutes right now).
- **Pass:** 0 over 2 minutes, and still 0 when repeated 3–5 times over at least 10 minutes. Because of the post-plug quiet windows, a single clean 2-minute window is not a pass.
- **Visual check:** the user reports whether the flashes are gone.

### Zero-cost and software steps, in order

1. **Soft link reset.** Run `betterdisplaycli perform -name=HDMI -reinitialize` (`-tagID=64` also works). Note the verb is `perform`, not `set`. The screen goes black briefly; nothing to revert. Expect temporary relief at best.
2. **Monitor menu (OSD).** Look for HDCP on/off, an HDMI version setting (1.4 vs 2.0), CEC or auto-source. Change one setting at a time and measure after each. Revert by restoring the old values or doing a factory reset. Apple's HDMI support page suggests toggling HDMI-CEC for displays that turn on and off unexpectedly: https://support.apple.com/en-us/108928. If a successful auth starts showing `maxHDCPContentType=0`, the monitor has stopped advertising HDCP 2.2.
3. **Full cold reset.**
   1. Unplug both external displays and shut the Mac down (not restart).
   2. Pull the Teros power cord from the wall for at least 60 s.
   3. Boot the Mac and connect only the Teros.
   4. Measure.

   Nothing to revert. This was the fix in the note.com case.
4. **Cable swap.** Put the HDMI cable that ran the Samsung cleanly on the Teros, or use a certified cable of 1 m or less, with no couplers. If the Teros has a second HDMI input, try that too. If possible, also run the Teros's current cable on the Samsung at the built-in port. Revert by putting the old cable back.
   - If the Teros stays clean on the good cable, the cable or DDC path is the cause.
   - If it still loops at about 30 per minute, the cable is mostly cleared.
5. **Power and ground isolation.** Run the Mac on battery (charger unplugged), with the Teros on its own outlet, then measure. Check `pmset -g batt` to confirm battery vs AC. Revert by plugging the charger back in.
6. **Already refuted, don't repeat:**
   - Changing the resolution or refresh rate (720p50 CEA gave 39 per minute; 1600x900 and 1360x768 about 32 each).
   - Switching between RGB Full and YCbCr: about 35 per minute either way. The link is already YCbCr (connectionMode id `2666139180121261632`).
7. **Custom EDID experiment (low odds).** Expose the Teros as a DVI-only display (no HDMI block) with 720p60 as the preferred mode.
   - **Needs BetterDisplay Pro.** This copy reports `proAvailable=off`. Buying a licence or starting a trial is the user's decision.
   - **Why the odds are low:** the BetterDisplay maintainer says EDID changes do not affect HDCP, and HDCP capability is read from the monitor over DDC, not from the EDID.
   - **Risk:** the Teros may go blank until reverted. The built-in screen and the Samsung stay usable.
   - **Steps:**
     1. Back up the current EDID: `betterdisplaycli get -tagID=64 -i2cEDID`
     2. Load the custom EDID:
        ```
        betterdisplaycli set -tagID=64 -customEDID=AP///////wAqWVAZAAAAAAogAQOALBd46v/1pVZJnSQWUFStzwCBQIGAlQABAQEBAQEBAQEBAR0AclHQHiBuKFUAuOYQAAAe/SVAoGCEGjAwIDUAuOYQAAAeAAAA/QAyTB5SEQAKICAgICAgAAAA/ABIRE1JCiAgICAgICAgACI=
        ```
     3. Apply it: `betterdisplaycli perform -tagID=64 -applyCustomEDID`
   - **Revert:** `betterdisplaycli perform -tagID=64 -applyFactoryEDID`, keep autoApplyCustomEDID off, or unplug and replug, or reboot. The override does not survive these.
8. **Report to Apple** through Feedback Assistant (Displays). Include the DCPEXT0 excerpt with `AUTH_ERROR_CAUSE=0x10` and the Samsung-vs-Teros path comparison. This has no short-term effect.

### Not recommended

- Any boot-arg, SIP or Reduced Security route. No known HDCP switch exists that way, and it would weaken system security.
- DisplayLink's Screen Recording permission. It only blocks protected playback; it does not stop the link-level loop.

## 3. Hardware fallbacks, ranked

1. **VGA, if the Teros has a VGA input.** This removes HDCP from the monitor completely. The likely model, Teros TE-1915S (19.5", 1600x900, 75 Hz), is listed with HDMI + VGA (https://www.falabella.com.pe/falabella-pe/product/152541182/monitor-teros-te-1915s-19-5-1600x900-hd-hdmi-vga-parlantes); the actual unit is unverified, so check the back.
   - Option A: an active HDMI→VGA converter on the built-in HDMI port, which keeps that port in use. About S/15–40 (unverified).
   - Option B: a USB-C→VGA adapter.
   - Trade-off: analog, so the picture is a bit softer. Revert by unplugging it.
2. **Port swap.** Samsung on the built-in HDMI port (proven clean for about 2 hours), Teros on USB-C through a USB-C→HDMI adapter. This is also the most useful diagnostic: if the loop follows the Teros, the monitor is confirmed as the cause.
   - Most adapters (Parade, Realtek, Apple's own) are also HDCP 2.2 repeaters, so this is not guaranteed to fix it. An HDMI 1.4 / 4K30 class adapter has a better chance.
   - USB-C→VGA in this layout avoids HDCP entirely.
3. **Powered HDMI 1x2 splitter** between the Mac's HDMI port and the Teros. This was the measured fix in NanoKVM #822. Behaviour varies by model:
   - Prefer one whose manual documents HDCP strip or HDCP 1.4 output. The Monoprice Blackbird 4K Pro splitter's DIP switch 4 "Active" mode strips HDCP: https://ollitest.gmu.edu/olliav/monoprice_21613_manual_201008.pdf
   - Generic S/39–50 splitters don't document it. Buy only with easy returns.
   - Protected video may not play on that screen. HDCP stripping may be legally restricted in some countries.
4. **DisplayLink USB adapter** with a real DisplayLink chip (DL-3xxx or DL-6xxx; avoid MS9132 and SM768). There is no HDCP on that link, but:
   - protected video stops working on all screens while it is active,
   - it costs CPU,
   - DisplayLink Manager support for macOS 27 is unverified.

   Source: https://kb.plugable.com/en_US/1339791
5. **Kramer PT-1C**, an EDID processor with an HDCP-OFF DIP switch. About US$130–150 (unverified) and must be imported. The quotes about it are from the Intel-Mac era, and its behaviour behind the MCDP repeater is untested. Sources: https://www.ravepubs.com/kramer-pt-1c and https://creativecow.net/?p=1569286
6. **Club3D CAC-1510-A**, a USB-C→DVI "HDCP OFF" adapter, plus a passive DVI→HDMI cable. No audio, and end-of-life at some retailers.
7. **Replace the monitor.**

I don't recommend an HDCP 2.2→1.4 "downgrader". The torn-down unit's Sil9679 chip handles only YUV 4:2:0 (https://tomverbeure.github.io/2023/11/26/Monoprice-Blackbird-4K-Pro-HDCP-Converter.html), and the converter may already be talking HDCP 1.4 to the Teros.

## 4. Still unknown

- Whether the same HDMI cable was used for the Samsung and the Teros.
- Whether this Teros unit has a VGA input, and its exact model.
- Whether the Teros's menu has any HDCP, HDMI-version or CEC setting.
- What the vendor debug registers mean (`HDCP_AUTH_ERROR_CAUSE` 0x10/0x02/0x01, `HDCP22_ON_HDMI_FAILURE_CAUSE` 0x01/0x02/0x08). There is no public documentation.
- Whether the converter talks HDCP 1.4 or 2.2 to the Teros.
- Why the same port used the non-repeater path for the Samsung and the repeater path for the Teros.
- Whether a power drain, a cable swap or an adapter stops the loop. None of these has been tested yet.
- Whether the flashes line up with each ~1.83 s reauth cycle and disappear during authenticated quiet windows. That needs the user to watch.
- Whether the Teros ever worked on this Mac before macOS 27.2.1 (installed 18 Nov 2026).
- Whether it misbehaves with another HDCP source, such as a Windows laptop or a streaming stick.
- Whether the visible symptoms come from the HDCP cycles or from a separate monitor or power-supply fault. A non-HDCP path (VGA or DisplayLink) would settle this.

Local analysis files are in `(carpeta temporal)/`; that folder can be cleared by a reboot, so anything worth keeping should be copied into the project folder.