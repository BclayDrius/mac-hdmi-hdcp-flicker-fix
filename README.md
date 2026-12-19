# MacBook Pro HDMI: artifacts, white flashes and blackouts every few seconds (HDCP 2.2 loop) — diagnosis and fixes

**[Español](#español) · [English](#english)**

**ES:** Monitor externo en el puerto HDMI de un Mac con chip Apple que tira artefactos, flashes blancos y se va a negro cada pocos segundos. Corre el script de abajo: si marca ~30 `reauth` por minuto en `/HDMI`, es este problema y lo que hay que hacer está en «Qué hacer, en orden».

**EN:** External monitor on an Apple silicon Mac's HDMI port that glitches, flashes white and goes black every few seconds. Run the script below: ~30 `reauth` per minute on `/HDMI` means this is your problem; see "Fix, in order".

Abre **Terminal** (Aplicaciones › Utilidades) y pega / Open **Terminal** (Applications › Utilities) and paste:

```bash
curl -fsSLO https://raw.githubusercontent.com/BclayDrius/mac-hdmi-hdcp-flicker-fix/master/scripts/hdcp-check.sh && zsh hdcp-check.sh 2
```

Con git / with git: `git clone https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix.git && cd mac-hdmi-hdcp-flicker-fix && zsh scripts/hdcp-check.sh 2`

---

## Español

### ¿Es tu caso?

- Mac con chip Apple (M1 o posterior) con **puerto HDMI propio**: MacBook Pro 14"/16" de 2021 en adelante, Mac mini o Mac Studio. El caso se midió en un MacBook Pro 14" M1 Pro. En Mac mini hay reportes parecidos y en Mac Studio no está verificado. No aplica a Mac con Intel.
- El monitor está enchufado a **ese puerto HDMI del Mac**, no a un adaptador USB‑C.
- Artefactos, flashes blancos, franjas, negro y vuelve, sin parar.
- El script marca **~30 `reauth` por minuto en un controlador con `/HDMI`**. `/HDMI` significa que el fallo pasa por el convertidor del puerto HDMI del Mac (`AppleDCPMCDP29XX`). Si los `reauth` salen en un controlador sin `/HDMI`, tu monitor está por USB‑C: la causa puede ser parecida, pero este caso no lo cubre.

### Cómo leer el resultado

Ejemplo real:

```
12-19 02:41 DCPEXT0 neg_fail 33
12-19 02:41 DCPEXT0/HDMI reauth 33
Total: reauth=65 auth_ok=0 neg_fail=65 unplug=0
  reauth en / on DCPEXT0/HDMI: 65
≈ 32.5 reauth/min: es el bucle HDCP de este repo (típico ~30/min).
```

- Cada línea es: fecha y minuto, controlador de pantalla, tipo de evento, cuántas veces. El primer y el último minuto pueden salir incompletos: fíjate en el total.
- `reauth`: un intento HDCP fallido. **~30 por minuto = este problema.** 0 = no hay bucle.
- `neg_fail`: macOS abortó la negociación; va a la par con `reauth`.
- `auth_ok`: autenticación HDCP correcta. Unas pocas al conectar el monitor es normal.
- `unplug`: el enlace se cayó entero (pantalla en negro más larga).
- `DCPEXT0`, `DCPEXT1`: macOS los numera según el orden en que conectas las pantallas, así que `DCPEXT0` no siempre es el HDMI. Por eso el script marca con `/HDMI` las líneas del convertidor HDMI.
- `zsh hdcp-check.sh --live` muestra el último minuto cada 30 segundos.

A mano, una línea por fallo:

```bash
/usr/bin/log show --last 2m --style compact --predicate 'process == "kernel" AND eventMessage CONTAINS "hdcpReauthenticationRequest"' | grep -c REAUTH_REQ
```

Más de ~40 en 2 minutos es este bucle. En el registro se ve así: `AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ: RxStatus=0x08:(null) REAUTH_REQ(null)(null)(null)`, seguido de `abortHDCPNegotiation status=0xe00002eb` (o `0xe00002c1`) y `Negotiation failed`.

### Causa

macOS activa **HDCP** (la protección anticopia del HDMI) en toda pantalla externa, aunque no estés viendo nada protegido. En los MacBook Pro el puerto HDMI pasa por un convertidor interno de DisplayPort a HDMI (MegaChips/Kinetic **MCDP2920**, confirmado en el MacBook Pro 14" de 2021) que además hace de repetidor HDCP: el Mac se autentica con el convertidor y el convertidor con tu monitor.

Si ese segundo paso falla, el convertidor avisa con `REAUTH_REQ` y macOS **reintenta cada ~1,8 s sin parar** (salvo ventanas tranquilas al azar). No baja a HDCP 1.4 y **no se conoce ningún ajuste para apagarlo**. Lo más probable es que cada intento fallido se vea como un parpadeo o artefacto; no está medido cuadro a cuadro.

Detalle técnico completo en el [reporte](docs/REPORTE.md).

### Qué hacer, en orden

Después de cada paso corre `zsh hdcp-check.sh 2` tres veces en unos 10 minutos. **Quedó resuelto** si las tres dan `reauth=0` y la pantalla ya no parpadea. Si sigue en ~30 por minuto, pasa al siguiente paso.

Gratis:

0. **Primero, suspende el Mac y despiértalo.** Menú Apple → Suspender (o cierra la tapa unos segundos) y vuelve a abrir. En mi caso el bucle llevaba 94 minutos seguidos sin un solo éxito y se cortó en la primera suspensión: el HDCP se autenticó al despertar y no volvió. Desde entonces cada vez que la pantalla despierta hay de 4 a 15 segundos de parpadeo y luego queda estable ([cronología](evidence/sleep-wake-timeline.txt)). Reiniciar el enlace con BetterDisplay no sirvió; suspender sí, probablemente porque apaga del todo el convertidor HDMI. Si el bucle vuelve, repite esto antes de nada.
1. **Reinicio en frío, desenchufando todo.** Apaga el Mac (Apagar, no Reiniciar). Desconecta el cable HDMI y desenchufa el **cable de corriente del monitor** del tomacorriente. Espera al menos 60 segundos. Vuelve a enchufar el monitor, prende el Mac y conecta solo ese monitor. Apagar el monitor con su botón no basta: su chip HDMI sigue con corriente.
2. **Menú del monitor.** Busca opciones de HDCP, versión HDMI (1.4/2.0) o CEC y cambia una a la vez. Muchos monitores genéricos no las tienen: si no aparecen, salta este paso.
3. **Otro cable HDMI** certificado, de 1 m o menos, sin uniones ni adaptadores. Busca «cable HDMI Premium High Speed certificado 1 m».
4. **Prueba cruzada.** Pon otro monitor en el HDMI del Mac y este monitor por USB‑C con un adaptador. Si el bucle sigue a este monitor, el problema es del monitor. Si el otro monitor también hace bucle en el HDMI, el problema está del lado del Mac.

Si sigue, saca a este monitor de la negociación HDCP:

5. **Entrada VGA del monitor**, si la tiene (conector azul de 15 pines atrás). Compra un «convertidor HDMI a VGA activo con audio» y un cable VGA; sigues usando el puerto HDMI del Mac. El HDCP termina en el convertidor y el monitor deja de participar, porque VGA no lleva HDCP. La imagen se ve un poco más suave por ser analógica.
6. **Splitter HDMI 1×2 con alimentación** entre el Mac y el monitor. Busca «splitter HDMI 1x2 HDCP strip» o «splitter HDMI 1x2 HDCP 1.4». Uno documentado es el Monoprice Blackbird 4K Pro (interruptor DIP 4 en «Active»). Los genéricos no lo documentan: cómpralo con devolución fácil. En un caso parecido con un Mac mini M4 bajó de un fallo cada 2 s a uno en 4 minutos ([NanoKVM #822](https://github.com/sipeed/NanoKVM/issues/822)).
7. **Adaptador DisplayLink** por USB (chip DL‑3xxx o DL‑6xxx). No usa HDCP. Costes: necesita DisplayLink Manager y el permiso de Grabación de pantalla, gasta algo de CPU, el video protegido deja de reproducirse en **todas** las pantallas mientras esté activo, y el soporte para macOS 27 no está verificado.

Con cualquiera de los tres, el script debería dejar de mostrar `reauth` en `/HDMI`. Si no, devuélvelo.

> Nota: los equipos que quitan HDCP pueden estar restringidos por ley en algunos países, y con ellos no se reproduce contenido protegido. Revisa la normativa local.

**Sí funcionó aquí:** suspender y despertar el Mac (paso 0).

**No funciona (probado aquí):** cambiar resolución, Hz o formato de color (RGB / YCbCr); reiniciar el enlace con BetterDisplay (`reinitialize`).

**No debería servir (según la investigación, no probado aquí):** un EDID personalizado. El HDCP se negocia con el monitor por DDC y no sale del EDID.

**No lo intentes:** boot-args o desactivar SIP. No se conoce ningún interruptor de HDCP por esa vía y desactivar SIP deja el Mac menos seguro.

### Documentación

- [Reporte técnico completo del caso](docs/REPORTE.md)
- [Post: mi monitor HDMI parpadea en el MacBook Pro](docs/post-es.md)
- [Investigación con fuentes](docs/research-synthesis-en.md) · [hallazgos y verificación](docs/research-raw-en.md)
- [Evidencia: EDID y muestra de registros](evidence/)

---

## English

### Is this you?

- Apple silicon Mac (M1 or later) with its **own HDMI port**: 14"/16" MacBook Pro 2021 or later, Mac mini or Mac Studio. Measured on a 14" M1 Pro MacBook Pro; similar reports exist for Mac mini; Mac Studio is unverified. Not Intel Macs.
- Monitor plugged into that built-in HDMI port, not a USB‑C adapter.
- Constant artifacts, white flashes, bands, black screen and back.
- The script shows **~30 `reauth` per minute on a controller marked `/HDMI`**. `/HDMI` means the failure goes through the Mac's HDMI converter (`AppleDCPMCDP29XX`). `DCPEXT0`/`DCPEXT1` numbers follow plug-in order, so `DCPEXT0` isn't always HDMI.

### Root cause

macOS turns on **HDCP** for every external display, even with no protected content. On MacBook Pros the HDMI port goes through an internal DP→HDMI converter (MegaChips/Kinetic **MCDP2920**, confirmed on the 2021 14" MacBook Pro) that acts as an HDCP 1.4/2.2 repeater: the Mac authenticates with the converter, the converter with your monitor.

If the second hop fails, the converter raises `REAUTH_REQ` and macOS **retries every ~1.8 s** (apart from random quiet windows). It never falls back to HDCP 1.4, and **no setting to disable HDCP is known** on Apple silicon. Each failed cycle most likely shows up as a glitch; this hasn't been measured frame by frame.

### Fix, in order

After each step run `zsh hdcp-check.sh 2` three times over ~10 minutes. **Fixed** = `reauth=0` all three times and no flashing.

0. **First, sleep and wake the Mac** (Apple menu → Sleep, or close the lid for a few seconds). Here the loop had run 94 minutes without a single success and stopped at the first sleep: HDCP authenticated on wake and the loop never came back. Since then each wake shows 4–15 s of flicker, then it's stable ([timeline](evidence/sleep-wake-timeline.txt)). BetterDisplay's link reset didn't help; sleep did, probably because it fully powers down the HDMI converter. If the loop returns, do this first.
1. **Full power cycle**: shut the Mac down (Shut Down, not Restart), unplug HDMI *and the monitor's power cord* from the wall, wait 60 s+, plug the monitor back in, boot the Mac and connect only that monitor.
2. **Monitor menu**: HDCP, HDMI version (1.4/2.0) or CEC options, one at a time. Skip if there are none.
3. **Certified HDMI cable** ≤ 1 m, no couplers ("Premium High Speed certified HDMI cable").
4. **Port swap test**: another monitor on the Mac's HDMI, this monitor on USB‑C. If the loop follows this monitor, it's the monitor.
5. **VGA input** (if the monitor has one) through an "active HDMI to VGA converter with audio". HDCP ends at the converter; VGA carries none.
6. **Powered 1×2 HDMI splitter** that strips HDCP ("HDMI 1x2 splitter HDCP strip"; e.g. Monoprice Blackbird 4K Pro, DIP 4 = Active). Measured on a similar Mac mini M4 loop ([NanoKVM #822](https://github.com/sipeed/NanoKVM/issues/822)).
7. **DisplayLink USB adapter** (DL‑3xxx/DL‑6xxx chip): no HDCP, but it needs DisplayLink Manager and the Screen Recording permission, costs CPU, blocks protected video on all screens while active, and macOS 27 support is unverified.

> Devices that strip HDCP may be legally restricted in some countries, and protected video won't play through them. Check local rules.

**Doesn't help (tested here):** resolution / refresh / RGB vs YCbCr, BetterDisplay `reinitialize`. **Not expected to help (research, not tested here):** a custom EDID (HDCP isn't negotiated from the EDID). **Don't try:** boot-args or disabling SIP — no HDCP switch is known there, and turning SIP off weakens your Mac's security.

Full write-up: [docs/post-en.md](docs/post-en.md).

---

Caso documentado por Barclay ([@BclayDrius](https://github.com/BclayDrius)), MacBook Pro 14" M1 Pro, macOS 27.2.1, diciembre de 2026. Investigación hecha con Claude Code. Licencia MIT.
