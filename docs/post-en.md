# External monitor on MacBook Pro HDMI flickers, glitches and goes black every few seconds: it's HDCP

*Barclay ([@BclayDrius](https://github.com/BclayDrius)) — December 2026*

I plugged a small generic monitor into the HDMI port of my MacBook Pro 14" M1 Pro (macOS 27.2.1). It went haywire: artifacts across the screen, white flashes over half the picture, a white band at the bottom, black, then back. Over and over. The same port had driven a big 3440×1440 ultrawide with no trouble.

## The tell-tale log lines

Every ~1.8 seconds, about 33 times a minute:

```
AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ: RxStatus=0x08 REAUTH_REQ
AppleDCPDPTXHDCP2Controller::abortHDCPNegotiation status=0xe00002eb
AppleDCPDPTXHDCP2Controller::hdcpAuthSessionActionGated Negotiation failed...
```

## What's going on

1. **macOS enables HDCP on every external display**, even when you're just looking at the desktop.
2. On 14"/16" MacBook Pros the HDMI port is not driven directly by the SoC. DisplayPort goes into an on-board **MegaChips/Kinetic MCDP2920** DP-to-HDMI converter, which acts as an **HDCP 1.4/2.2 repeater**: the Mac authenticates with the converter, the converter authenticates with the monitor.
3. With this monitor, **the second hop never completes**. The converter raises `REAUTH_REQ` (bit 3 of the DP HDCP 2.2 `RxStatus` register: "repeater upstream became unauthenticated"). `LINK_FAILED` (bit 4) is never set, so the Mac→converter link itself is fine.
4. macOS aborts, waits ~1.6 s and retries HDCP 2.2. **It never falls back to HDCP 1.4 and there is no user-facing way to turn HDCP off** on Apple Silicon: not in System Settings, not in BetterDisplay (its developer confirms negotiation is done in the DCP firmware), not via `defaults`, boot-args or SIP.

Resolution, refresh rate and RGB/YCbCr made no measurable difference (~32 failures/min in every mode), and neither did unplugging the other monitor.

## Check in 30 seconds

```bash
git clone https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix.git
cd mac-hdmi-hdcp-flicker-fix
./scripts/hdcp-check.sh 2       # or --live
```

Dozens of `reauth` per minute on `DCPEXT0`/`DCPEXT1` means you have this problem. The script is read-only.

## What to do

Free first (measure after each):

1. **Cold drain**: unplug HDMI *and the monitor's power cord* for 60 s+, shut the Mac down, reconnect only that monitor. The monitor's soft power button keeps its HDMI chip powered.
2. **Monitor OSD**: HDCP, HDMI version (1.4/2.0) or CEC options.
3. **Different certified HDMI cable**, ≤ 1 m, no couplers.

If it persists, take HDCP out of the chain:

4. **Monitor's VGA input** through an active HDMI→VGA converter (still uses the Mac's HDMI port; VGA has no HDCP).
5. **Powered 1×2 HDMI splitter** between Mac and monitor. One user measured an identical Mac mini M4 loop drop from one failure every 2 s to one in 4 minutes ([NanoKVM #822](https://github.com/sipeed/NanoKVM/issues/822)). Prefer one whose manual documents "HDCP strip" / HDCP 1.4 output.
6. **DisplayLink USB adapter**: no HDCP, at some CPU cost.

Don't bother with: resolution/refresh changes, forcing RGB or YCbCr, custom EDIDs, boot-args, disabling SIP.

Full technical report (Spanish), measurements and all sources: [github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix](https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix).

*Keywords: MacBook Pro HDMI flickering, external monitor turns off and on Mac, HDMI artifacts M1 Pro, monitor goes black every few seconds macOS, HDCP Apple Silicon, REAUTH_REQ, abortHDCPNegotiation 0xe00002eb 0xe00002c1, AppleDCPMCDP29XX, MCDP2920.*
