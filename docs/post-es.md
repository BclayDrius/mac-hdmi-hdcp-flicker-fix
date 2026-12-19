# Mi monitor HDMI parpadea, tira artefactos y se va a negro en el MacBook Pro: era HDCP

*Barclay ([@BclayDrius](https://github.com/BclayDrius)) — diciembre de 2026*

Conecté un monitor Teros pequeño al puerto HDMI de mi MacBook Pro 14" M1 Pro (macOS 27.2.1) y se volvió loco: artefactos en toda la pantalla, flashes blancos que cubrían media imagen, una franja blanca abajo, negro, y vuelta a empezar. Cambiar la resolución parecía ayudar un rato y luego no. El mismo puerto me había servido sin problemas con un ultrawide 2K enorme.

Si te pasa algo parecido, esto es lo que encontré después de revisar los registros del kernel y de investigar a fondo.

## No es la resolución, ni el cable de video "dañado", ni macOS colgado

En los registros del sistema aparecía esto **cada 1,8 segundos**:

```
AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ: RxStatus=0x08 REAUTH_REQ
AppleDCPDPTXHDCP2Controller::abortHDCPNegotiation status=0xe00002eb
AppleDCPDPTXHDCP2Controller::hdcpAuthSessionActionGated Negotiation failed...
```

Unas 33 veces por minuto. Cada una de esas líneas es un parpadeo en el monitor.

## Qué está pasando

1. **macOS activa HDCP en todas las pantallas externas**, aunque solo tengas el escritorio abierto. HDCP es el cifrado anticopia del HDMI.
2. En los MacBook Pro 14"/16", el puerto HDMI **no sale directo del chip M1**. Pasa por un convertidor de DisplayPort a HDMI (MegaChips/Kinetic MCDP2920) que, además, hace de *repetidor HDCP*: el Mac se autentica con el convertidor y el convertidor se autentica con tu monitor.
3. Con mi monitor, **ese segundo paso falla**. El convertidor avisa al Mac con `REAUTH_REQ` (el bit 3 de `RxStatus`, "el repetidor quedó sin autenticar").
4. macOS aborta, espera ~1,6 s y vuelve a intentar con HDCP 2.2. **Nunca baja a HDCP 1.4 y no existe ningún ajuste para apagarlo.** Ni en Ajustes del Sistema, ni en BetterDisplay, ni con comandos de terminal.

Lo comprobé midiendo: con 720p, 900p, 768p, RGB o YCbCr, el ritmo de fallos era el mismo (~32/min). Tampoco cambiaba al desconectar el otro monitor.

## Cómo saber si es tu caso (30 segundos)

```bash
git clone https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix.git
cd mac-hdmi-hdcp-flicker-fix
./scripts/hdcp-check.sh 2
```

Si salen decenas de `reauth` por minuto en `DCPEXT0` o `DCPEXT1`, es esto. El script solo lee registros.

## Qué hacer

**Primero, gratis** (mide después de cada uno):

1. **Drenaje en frío.** Desconecta el HDMI y *el cable de corriente del monitor* durante un minuto, apaga el Mac (apagar, no reiniciar) y vuelve a conectar solo ese monitor. El botón de apagado del monitor no basta: su chip HDMI sigue con corriente.
2. **Menú del monitor:** opciones de HDCP, versión HDMI o CEC.
3. **Otro cable HDMI**, certificado y corto.

**Si sigue, saca el HDCP del camino:**

4. **Entrada VGA** del monitor con un convertidor activo HDMI → VGA. Sigues usando el puerto HDMI del Mac y VGA no tiene HDCP.
5. **Splitter HDMI 1×2 con alimentación** entre el Mac y el monitor. En un caso igual con un Mac mini M4 bajó de un fallo cada 2 s a uno en 4 minutos. Mejor si el manual dice "HDCP strip" o salida HDCP 1.4.
6. **Adaptador DisplayLink** por USB: no usa HDCP, a cambio de algo de CPU.

**No pierdas tiempo con:** cambiar resolución o Hz, forzar RGB/YCbCr, EDID personalizados, *boot-args* o desactivar SIP. Ninguno toca el HDCP.

## Más detalle

El reporte técnico completo, con los registros, cada prueba y las fuentes (especificaciones HDCP, hoja de datos del convertidor, casos en foros de Apple, MacRumors, GitHub), está en el repositorio: [github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix](https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix).

*Palabras clave: MacBook Pro HDMI parpadea, monitor se apaga y prende Mac, artefactos HDMI Mac M1, pantalla negra intermitente HDMI macOS, HDCP Mac Apple Silicon, REAUTH_REQ, abortHDCPNegotiation 0xe00002eb, AppleDCPMCDP29XX.*
