# Mi monitor HDMI parpadea, tira artefactos y se va a negro en el MacBook Pro: era HDCP

*Barclay ([@BclayDrius](https://github.com/BclayDrius)) — diciembre de 2026*

Conecté un monitor Teros pequeño al puerto HDMI de mi MacBook Pro 14" M1 Pro (macOS 27.2.1) y se volvió loco: artefactos en toda la pantalla, flashes blancos sobre media imagen, una franja blanca abajo, negro, y vuelta a empezar. Cambiar la resolución parecía ayudar un rato y luego no. Antes había usado un ultrawide 2K enorme sin problemas, aunque después vi en los registros que la última vez esa señal fue por USB‑C y no por el convertidor HDMI del Mac, así que no sirve como comparación.

Si te pasa algo parecido, esto es lo que encontré revisando los registros del sistema y la documentación técnica.

## No es la resolución ni macOS colgado

En los registros aparecía este ciclo **cada ~1,8 segundos**:

```
AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ: RxStatus=0x08:(null) REAUTH_REQ(null)(null)(null)
AppleDCPDPTXHDCP2Controller::abortHDCPNegotiation status=0xe00002eb
AppleDCPDPTXHDCP2Controller::hdcpAuthSessionActionGated Negotiation failed...
```

Unas 33 veces por minuto. Todo indica que cada uno de esos ciclos fallidos es uno de los parpadeos, aunque no lo medí cuadro a cuadro.

## Qué está pasando

1. **macOS activa HDCP en todas las pantallas externas**, aunque solo tengas el escritorio abierto. HDCP es el cifrado anticopia del HDMI.
2. En los MacBook Pro 14"/16" el puerto HDMI **no sale directo del chip**. Pasa por un convertidor de DisplayPort a HDMI (MegaChips/Kinetic MCDP2920) que además hace de *repetidor HDCP*: el Mac se autentica con el convertidor y el convertidor con tu monitor.
3. Con mi monitor, **ese segundo paso casi nunca termina**. El convertidor avisa al Mac con `REAUTH_REQ` (bit 3 de `RxStatus`: "el repetidor quedó sin autenticar").
4. macOS aborta, espera ~1,6 s y vuelve a intentar con HDCP 2.2. **No baja a HDCP 1.4 y no se conoce ningún ajuste para apagarlo**: ni en Ajustes del Sistema, ni en BetterDisplay, ni por terminal.

Lo comprobé midiendo: con 720p, 900p o 768p, en RGB o YCbCr, el ritmo era el mismo (~32 a 36 por minuto). Tampoco cambiaba con el otro monitor desconectado.

## Cómo saber si es tu caso (30 segundos)

Abre Terminal y pega:

```bash
curl -fsSLO https://raw.githubusercontent.com/BclayDrius/mac-hdmi-hdcp-flicker-fix/master/scripts/hdcp-check.sh && zsh hdcp-check.sh 2
```

Si salen unos 30 `reauth` por minuto en un controlador marcado `/HDMI`, es esto. Ojo: macOS numera `DCPEXT0`, `DCPEXT1`… según el orden en que conectas las pantallas, así que `DCPEXT0` no siempre es el HDMI; por eso el script marca con `/HDMI` las líneas del convertidor. Solo lee registros, no cambia nada.

## Qué hacer

Después de cada paso, mide tres veces en unos 10 minutos. Quedó resuelto si las tres dan `reauth=0`.

**Primero, gratis:**

0. **Suspende el Mac y despiértalo** (menú Apple → Suspender, o cierra la tapa unos segundos). En mi caso el bucle llevaba 94 minutos sin un solo éxito y se cortó en la primera suspensión; desde entonces cada despertar trae unos segundos de parpadeo y luego queda estable. Reiniciar el enlace con BetterDisplay no sirvió.
1. **Reinicio en frío, desenchufando todo.** Apaga el Mac (Apagar, no Reiniciar). Desconecta el HDMI y desenchufa *el cable de corriente del monitor* del tomacorriente. Espera un minuto, vuelve a enchufar el monitor, prende el Mac y conecta solo ese monitor. El botón de apagado del monitor no basta: su chip HDMI sigue con corriente.
2. **Menú del monitor:** opciones de HDCP, versión HDMI o CEC, si las tiene.
3. **Otro cable HDMI**, certificado y de 1 m o menos.
4. **Prueba cruzada:** otro monitor en el HDMI del Mac y este por USB‑C. Así sabes si el problema sigue al monitor o al Mac.

**Si sigue, saca a tu monitor de la negociación HDCP:**

5. **Entrada VGA** del monitor con un convertidor activo HDMI → VGA. Sigues usando el puerto HDMI del Mac; el HDCP termina en el convertidor y VGA no lo lleva.
6. **Splitter HDMI 1×2 con alimentación** entre el Mac y el monitor. En un caso parecido con un Mac mini M4 (macOS 26.2) bajó de un fallo cada 2 s a uno en 4 minutos. Mejor si el manual dice "HDCP strip" o salida HDCP 1.4.
7. **Adaptador DisplayLink** por USB: no usa HDCP, a cambio de algo de CPU y de no poder ver video protegido mientras esté activo.

> Ojo: los equipos que quitan HDCP pueden estar restringidos por ley en algunos países y con ellos no se reproduce contenido protegido.

**No pierdas tiempo con:** cambiar resolución o Hz, forzar RGB/YCbCr o EDID personalizados; ninguno toca el HDCP. Y no desactives SIP ni pongas *boot-args*: no se conoce ningún interruptor de HDCP por esa vía y el Mac queda menos seguro.

## Más detalle

El reporte técnico, con los registros, cada prueba y las fuentes (especificaciones HDCP, hoja de datos del convertidor, casos en foros de Apple, MacRumors y GitHub), está en el repositorio: [github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix](https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix).

*Palabras clave: MacBook Pro HDMI parpadea, monitor se apaga y prende Mac, artefactos HDMI Mac M1, pantalla negra intermitente HDMI macOS, HDCP Mac Apple Silicon, REAUTH_REQ, abortHDCPNegotiation 0xe00002eb, AppleDCPMCDP29XX.*
