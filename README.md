# MacBook Pro HDMI: artifacts, white flashes and blackouts every few seconds (HDCP 2.2 loop) — diagnosis and fixes

**[Español](#español) · [English](#english)**

Monitor externo por el puerto HDMI de un Mac con Apple Silicon que muestra artefactos, flashes blancos y se va a negro cada pocos segundos. External monitor on an Apple Silicon Mac's HDMI port that glitches, flashes white and goes black every few seconds.

```bash
git clone https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix.git
cd mac-hdmi-hdcp-flicker-fix
./scripts/hdcp-check.sh 2
```

---

## Español

### ¿Es tu caso?

- MacBook Pro 14"/16" (M1 Pro/Max en adelante) o Mac mini/Studio, con un monitor conectado al **puerto HDMI del Mac**.
- El monitor muestra artefactos, flashes blancos, franjas, se va a negro y vuelve, sin parar.
- En otro equipo el monitor funciona, o con otro monitor el Mac funciona.
- El script de arriba muestra decenas de `reauth` por minuto.

### Causa en una frase

macOS activa **HDCP** (la protección anticopia del HDMI) en toda pantalla externa aunque no estés viendo nada protegido. En los MacBook Pro el puerto HDMI pasa por un convertidor interno (MegaChips/Kinetic **MCDP2920**) que hace de repetidor HDCP. Si ese convertidor no logra autenticarse con tu monitor, macOS **reintenta cada ~1,8 s para siempre**, no baja a HDCP 1.4 y **no hay ningún ajuste para apagarlo**. Cada intento fallido es un parpadeo o artefacto en tu pantalla.

### Cómo confirmarlo

```bash
./scripts/hdcp-check.sh 2      # últimos 2 minutos
./scripts/hdcp-check.sh --live # en vivo
```

Si ves `reauth` y `neg_fail` en `DCPEXT0`/`DCPEXT1` a ritmo de ~30 por minuto, es esto. El script solo lee los registros del sistema, no cambia nada.

A mano:

```bash
/usr/bin/log show --last 2m --style compact --predicate 'process == "kernel" AND eventMessage CONTAINS "REAUTH_REQ"'
```

Líneas típicas: `AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ: RxStatus=0x08 REAUTH_REQ`, `abortHDCPNegotiation status=0xe00002eb`, `Negotiation failed`.

### Qué hacer, en orden

Gratis (mide después de cada paso, 2 minutos, varias veces):

1. **Drenaje en frío**: desconecta el HDMI y el **cable de corriente del monitor** de la pared 60 s o más, apaga el Mac, enciende y conecta solo ese monitor.
2. **Menú del monitor**: busca HDCP, versión HDMI (1.4/2.0) o CEC y cámbialos de a uno.
3. **Otro cable HDMI**, certificado, de 1 m o menos, sin uniones.

Si no basta, saca el HDCP del camino:

4. **Entrada VGA del monitor** con un convertidor activo HDMI → VGA (sigues usando el puerto HDMI del Mac). VGA no tiene HDCP.
5. **Splitter HDMI 1×2 con alimentación** entre el Mac y el monitor, idealmente uno que documente "HDCP strip" o salida HDCP 1.4.
6. **Adaptador DisplayLink** por USB (no usa HDCP; consume CPU).

No funciona (probado): cambiar resolución, Hz o formato de color; reiniciar el enlace con BetterDisplay; EDID personalizado; boot-args o desactivar SIP (no existe interruptor de HDCP).

### Documentación

- [Reporte técnico completo del caso](docs/REPORTE.md)
- [Post: por qué tu monitor HDMI parpadea en el Mac](docs/post-es.md)
- [Investigación con fuentes y verificación](docs/research-synthesis-en.md) · [hallazgos crudos](docs/research-raw-en.md)
- [Evidencia: EDID y muestra de registros](evidence/)

---

## English

### Is this you?

- MacBook Pro 14"/16" (M1 Pro/Max or later) or Mac mini/Studio, monitor on the **Mac's built-in HDMI port**.
- Constant artifacts, white flashes, bands, black screen and back.
- `./scripts/hdcp-check.sh 2` shows dozens of `reauth` per minute.

### Root cause

macOS turns on **HDCP** for every external display, even with no protected content. On MacBook Pros the HDMI port goes through an internal DP→HDMI converter (MegaChips/Kinetic **MCDP2920**) that acts as an HDCP 1.4/2.2 repeater. If that converter can't finish authenticating with your monitor, the kernel logs `RxStatus=0x08 REAUTH_REQ`, aborts (`0xe00002eb`/`0xe00002c1`) and **retries every ~1.8 s forever**. It never falls back to HDCP 1.4 and there is **no user setting to disable HDCP** on Apple Silicon. Each failed cycle shows up as a glitch on screen.

### Fix, in order

1. Cold drain: unplug HDMI **and the monitor's power cord** for 60 s+, shut the Mac down, boot with only that monitor.
2. Monitor OSD: HDCP / HDMI version / CEC options.
3. Certified HDMI cable ≤ 1 m, no couplers.
4. Take HDCP out of the path: monitor's **VGA input** via an active HDMI→VGA converter, a **powered HDMI 1×2 splitter** that strips HDCP, or a **DisplayLink** adapter.

Doesn't help (tested): resolution / refresh / RGB vs YCbCr, BetterDisplay `reinitialize`, custom EDID, boot-args or SIP (no HDCP switch exists).

Full English write-up: [docs/post-en.md](docs/post-en.md).

---

Caso documentado por Barclay ([@BclayDrius](https://github.com/BclayDrius)), MacBook Pro 14" M1 Pro, macOS 27.2.1, diciembre de 2026. Investigación hecha con Claude Code. Licencia MIT.
