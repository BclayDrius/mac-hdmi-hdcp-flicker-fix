# External monitor on MacBook Pro HDMI flickers, glitches and goes black every few seconds: it's HDCP

*Barclay ([@BclayDrius](https://github.com/BclayDrius)) — December 2026*

I plugged a small generic monitor into the HDMI port of my MacBook Pro 14" M1 Pro (macOS 27.2.1). It went haywire: artifacts across the screen, white flashes over half the picture, a white band at the bottom, black, then back. Over and over. I'd used a big 3440×1440 ultrawide before without trouble, but the logs later showed that session went over USB‑C, not through the Mac's HDMI converter, so it isn't a fair comparison.

## The tell-tale log lines

One cycle every ~1.8 seconds, about 33 a minute:

```
AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ: RxStatus=0x08:(null) REAUTH_REQ(null)(null)(null)
AppleDCPDPTXHDCP2Controller::abortHDCPNegotiation status=0xe00002eb
AppleDCPDPTXHDCP2Controller::hdcpAuthSessionActionGated Negotiation failed...
```

Each failed cycle most likely shows up as one of the glitches, though I haven't measured it frame by frame.

## What's going on

1. **macOS enables HDCP on every external display**, even when you're just looking at the desktop.
2. On 14"/16" MacBook Pros the HDMI port is not driven directly by the SoC. DisplayPort goes into an on-board **MegaChips/Kinetic MCDP2920** DP-to-HDMI converter, which acts as an **HDCP 1.4/2.2 repeater**: the Mac authenticates with the converter, the converter with the monitor.
3. With this monitor, **the second hop almost never completes** (in the dominant failure it never reaches READY; occasionally it authenticates and drops within seconds). The converter raises `REAUTH_REQ`, bit 3 of the DP HDCP 2.2 `RxStatus` register ("repeater upstream became unauthenticated"). `LINK_FAILED` (bit 4) is never set, so the Mac→converter link itself looks fine.
4. macOS aborts, waits ~1.6 s and retries HDCP 2.2. **It never falls back to HDCP 1.4, and no user-facing way to turn HDCP off is known** on Apple silicon: not in System Settings, not in BetterDisplay (its developer says negotiation happens in the display coprocessor), and no known `defaults` key or boot-arg.

Resolution, refresh rate and RGB/YCbCr made no measurable difference (~32–36 failures/min in every mode), and neither did unplugging the other monitor.

## Check in 30 seconds

Open Terminal and paste:

```bash
curl -fsSLO https://raw.githubusercontent.com/BclayDrius/mac-hdmi-hdcp-flicker-fix/master/scripts/hdcp-check.sh && zsh hdcp-check.sh 2
```

About 30 `reauth` per minute on a controller marked `/HDMI` means you have this problem. `DCPEXT` numbers follow plug-in order, so `DCPEXT0` isn't always HDMI; the script tags the HDMI converter's lines with `/HDMI`. It's read-only.

## What to do

After each step, measure three times over ~10 minutes. Fixed = `reauth=0` all three times.

Free first:

0. **Sleep and wake the Mac** (Apple menu → Sleep, or close the lid for a few seconds). Here the loop had run 94 minutes without a single success and stopped at the first sleep; since then each wake brings a few seconds of flicker and then it's stable. BetterDisplay's link reset didn't help.
1. **Full power cycle**: shut the Mac down (Shut Down, not Restart), unplug HDMI *and the monitor's power cord* from the wall, wait 60 s+, plug the monitor back in, boot the Mac and connect only that monitor. The monitor's soft power button keeps its HDMI chip powered.
2. **Monitor menu**: HDCP, HDMI version (1.4/2.0) or CEC options, if any.
3. **Different certified HDMI cable**, ≤ 1 m, no couplers.
4. **Port swap**: another monitor on the Mac's HDMI, this one on USB‑C, to see whether the loop follows the monitor or the Mac.

If it persists, take this monitor out of the HDCP handshake:

5. **Monitor's VGA input** through an active HDMI→VGA converter (still uses the Mac's HDMI port; HDCP ends at the converter, VGA carries none).
6. **Powered 1×2 HDMI splitter** between Mac and monitor. One user measured a similar loop on a Mac mini M4 (macOS 26.2) drop from one failure every 2 s to one in 4 minutes ([NanoKVM #822](https://github.com/sipeed/NanoKVM/issues/822)). Prefer one whose manual documents "HDCP strip" / HDCP 1.4 output.
7. **DisplayLink USB adapter**: no HDCP, at some CPU cost, and protected video won't play on any screen while it's active.

> Devices that strip HDCP may be legally restricted in some countries, and protected video will not play through them.

Don't bother with: resolution/refresh changes, forcing RGB or YCbCr, custom EDIDs. And don't disable SIP or set boot-args: no HDCP switch is known there, and it weakens your Mac's security.

Full technical report (Spanish), measurements and all sources: [github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix](https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix).

*Keywords: MacBook Pro HDMI flickering, external monitor turns off and on Mac, HDMI artifacts M1 Pro, monitor goes black every few seconds macOS, HDCP Apple Silicon, REAUTH_REQ, abortHDCPNegotiation 0xe00002eb 0xe00002c1, AppleDCPMCDP29XX, MCDP2920.*
