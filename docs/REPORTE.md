# Reporte técnico: pantalla HDMI con artefactos, flashes blancos y apagones en MacBook Pro M1 Pro

Autor del caso: Barclay ([@BclayDrius](https://github.com/BclayDrius)). Diagnóstico e investigación hechos con Claude Code, 19 de diciembre de 2026.

## 1. Equipo

| | |
|---|---|
| Mac | MacBook Pro 14" 2021, M1 Pro (MacBookPro18,1), 32 GB |
| macOS | 27.2.1 (26B131) |
| Pantalla con problema | Monitor genérico **Teros** pequeño. EDID: fabricante `JRY`, nombre `HDMI`, producto 6480, fabricado en 2022. Preferido 1600×900 @ 59,67 Hz; también 1360×768 y 720p/480p/576p |
| Conexión | **Puerto HDMI interno** del MacBook. En `ioreg`: `Port-HDMI@1` → `dispext0` / `dcpext0`, `Transport Upstream=DP Downstream=HDMI`, driver `AppleDCPMCDP29XX` |
| Otra pantalla | Samsung Odyssey S34CG50 (3440×1440 @ 100 Hz) por USB‑C/DisplayPort |

El puerto HDMI de los MacBook Pro 14"/16" no sale directo del chip. El M1 Pro manda DisplayPort a un convertidor **Kinetic/MegaChips MCDP2920** soldado en la placa, que lo transforma en HDMI. Ese convertidor también hace de **repetidor HDCP 1.4/2.2**: el Mac se autentica con el convertidor y el convertidor se autentica por su cuenta con el monitor.

## 2. Síntomas

- Artefactos en toda la pantalla.
- Flashes blancos sobre ~60 % de la imagen y una franja blanca abajo (~10 %).
- La pantalla se va a negro y vuelve, una y otra vez.
- A simple vista parece ir peor a resolución alta. **Las mediciones no lo confirman** (ver sección 5).

## 3. Qué dicen los registros del sistema

Cada ~1,8 segundos aparece esta secuencia en el controlador de pantalla `DCPEXT0`:

```
AppleDCPDPTXController::handleIrqHpdEvent dispatching IRQ_HPD
AppleDCPMCDP29XX::handleHDCP2IRQ CP_IRQ: RxStatus=0x08:(null) REAUTH_REQ(null)(null)(null)
AppleDCPMCDP29XX::hdcpReauthenticationRequest REAUTH_REQ
AppleDCPMCDP29XX::printHDCPDebugReg REAUTH_REQ: HDCP22_ON_DP_DEBUG_CONTROL_STATUS=0x00, HDCP_AUTH_ERROR_CAUSE=0x10, HDCP22_ON_HDMI_FAILURE_CAUSE=0x00 0x00
AppleDCPDPTXHDCP2Controller::abortHDCPNegotiation status=0xe00002eb
AppleDCPDPTXHDCP2Controller::hdcpAuthSessionActionGated Negotiation failed...
AppleDCPDPTXHDCP2Controller::hdcpAuthSessionActionGated authenticated=0 negotiating=1 ... state=101 → 102 → 105 → 108 → 112 → 117
```

Muestra real en [`evidence/hdcp-cycle-sample.log`](../evidence/hdcp-cycle-sample.log). Ojo: esa muestra (01:51) es de la variante rara (`HDCP_AUTH_ERROR_CAUSE=0x01`), con espera variable entre intentos. El ciclo dominante (`HDCP_AUTH_ERROR_CAUSE=0x10`, `HDCP22_ON_HDMI_FAILURE_CAUSE=0x00`, cada ~1,83 s, `REAUTH_REQ` ~50 ms después del estado 117) está en [`evidence/hdcp-cycle-dominant.log`](../evidence/hdcp-cycle-dominant.log).

Cómo se lee:

1. **`RxStatus=0x08` es el bit `REAUTH_REQ`** del registro de estado HDCP 2.2 de DisplayPort (bit 3; `drm_dp.h` en Linux, especificación *HDCP on DisplayPort* Rev 2.2). Significa que **el lado de entrada del repetidor pasó a "no autenticado"**. Aquí el repetidor es el convertidor MCDP2920.
2. El bit 4 (`LINK_FAILED`) **nunca** aparece, y `checkLinkGated` informa `Stable=YES`. Es decir, **el enlace entre el Mac y el convertidor está bien**. Lo que se cae es la autenticación entre el convertidor y el monitor.
3. En el fallo dominante (393 de 459 eventos en 26 h, y 498 de 498 en una ventana de 15 min), el `REAUTH_REQ` llega 50–90 ms después del intercambio de la clave de sesión, antes de llegar a `READY`. **El convertidor nunca termina de autenticarse con el monitor.**
4. `0xe00002eb` (`kIOReturnAborted`) y `0xe00002c1` (`kIOReturnNotPrivileged`) son códigos de IOKit de Apple, no mensajes del monitor.
5. **El HDCP lo pide macOS solo**, sin ningún video protegido en pantalla: `Processed CPDesired<1>` y `updateCPConfiguration cpTypesMask=0x1 hdcp.protocolMask=0x3` aparecen en cada ciclo, y el bucle empezó antes de que hubiera algún reproductor DRM abierto.
6. **macOS no baja a HDCP 1.x** cuando falla la 2.2: reintenta la 2.2 cada ~1,8 s indefinidamente. Es compatible con las especificaciones (la de HDMI obliga al convertidor a reintentar al menos cada 2 s con el monitor conectado; la de DisplayPort permite al Mac reintentar), pero la especificación no se lo exige al Mac.
7. De vez en cuando además hay un corte completo (`VideoInterface::Unplug` / `Plug`): varios entre las 01:39 y las 01:48, pocos después. Probablemente es el negro largo, aunque falta confirmarlo mirando la pantalla.

Los significados exactos de los registros privados del convertidor (`HDCP_AUTH_ERROR_CAUSE`, `HDCP22_ON_HDMI_FAILURE_CAUSE`) **no están documentados públicamente**.

## 4. Causa

**La autenticación HDCP entre el convertidor HDMI interno del Mac (MCDP2920, en modo repetidor) y el receptor HDMI del monitor Teros falla una y otra vez. macOS activa HDCP en toda pantalla externa, no se conoce forma de que el usuario lo desactive y no baja a HDCP 1.4, así que reintenta cada ~1,8 s.** Lo más probable es que cada intento fallido se vea como artefactos o flashes, y que los cortes completos del enlace sean los negros largos (no medido cuadro a cuadro).

Qué está probado y qué no:

| Afirmación | Estado |
|---|---|
| El fallo está en el tramo convertidor → monitor, no en el tramo Mac → convertidor | Muy probable: inferencia fuerte de los registros (`REAUTH_REQ` sin `LINK_FAILED`, `Stable=YES`). No descarta un fallo del modo repetidor del convertidor o de macOS, que nunca se vio funcionar en este Mac |
| Lo dispara HDCP, que macOS activa por su cuenta | Probado que aparece sin contenido protegido; no se conoce ningún ajuste para apagarlo |
| No depende de la resolución ni de la codificación de color | Probado (ver sección 5) |
| No depende del ultrawide | Probado: con la Teros como única pantalla externa (01:39–01:43) hubo ~30 reautenticaciones/min, lo mismo que con las dos |
| Que la culpa sea del firmware HDCP del monitor, del cable o de una incompatibilidad del convertidor con este monitor | **Sin determinar todavía**: requiere las pruebas físicas de la sección 6 |

> Corrección: en un primer momento dije que el Samsung había funcionado perfecto "en ese mismo HDMI" la noche anterior. Revisando los registros, esa sesión (22:31) usó `DCPDP13Service`, que es DisplayPort directo por USB‑C, sin el convertidor HDMI. **No sirve como prueba de que el puerto HDMI funcione bien con HDCP.** Los registros del Mac solo cubren desde el 18/12 a las 00:47, y en ese periodo el convertidor HDMI (`AppleDCPMCDP29XX`) solo se usó con la Teros (desde la 01:39 del 19/12). Que el Samsung funcionara bien por HDMI antes es un dato del usuario, cierto pero sin registro para comparar. La comparación decisiva es la prueba cruzada de la sección 6.

## 5. Pruebas hechas en el Mac (todas reversibles)

Medido con [`scripts/hdcp-check.sh`](../scripts/hdcp-check.sh) a partir de los registros del sistema.

| Hora | Cambio | Reautenticaciones/min | Resultado |
|---|---|---|---|
| 01:53 | 1280×720 a 60 Hz (macOS mantiene en el cable la señal 1600×900 y escala) | 5 | Ventana tranquila casual, no reproducible |
| 01:55 | 1280×720 a 50 Hz, 720p real (74,25 MHz) | 35–36 (39 en la primera lectura) | Igual: la diferencia con 1600×900 está dentro del ruido |
| 01:56 | 1600×900 a 60 Hz | ~32 | Igual |
| 01:57 | 1360×768 a 60 Hz | ~32 | Igual |
| 02:07–02:08 | Línea base, YCbCr 4:4:4 rango limitado | 33 | — |
| 02:08:58–02:10:48 | BetterDisplay `connectionMode` → RGB 8 bit rango completo (colorID 71) | 35–36 | Sin efecto; revertido a YCbCr limitado (colorID 74) a las 02:10:48 |
| 02:14 | BetterDisplay `connected off` (desconectar por software) | — | No disponible sin Pro |
| 02:30 | BetterDisplay `perform -reinitialize` (reinicio del enlace) | 32,5 | Sin efecto |
| — | DDC/CI hacia el monitor (para cambiar su menú) | — | El monitor no responde a DDC |
| 03:12:56 | **El Mac se suspende** (pantallas apagadas 3 s) y despierta | 0 | **Resuelve el bucle.** Primer `authenticated=1` en 94 minutos; no vuelve |

Además, tras algunas reconexiones aparecen ventanas tranquilas al azar (31 s, 213 s, 348 s). Por eso **una sola medición de 1 minuto no sirve para comparar**: hay que medir 2 minutos, varias veces, durante al menos 10 minutos.

### 5.1 Actualización (15:45): la suspensión cortó el bucle

Después de 94 minutos de bucle continuo (01:39–03:13, ~33 reautenticaciones por minuto y ningún éxito), el Mac se suspendió a las 03:12:56. Al despertar, a las 03:12:59, el HDCP se autenticó por primera vez y el bucle no volvió. Desde entonces cada vez que la pantalla despierta hay una ráfaga corta (4 a 12 reintentos, 4 a 15 s) que termina en `authenticated=1`. Entre 14:33 y 15:45, con el monitor en uso, hubo un solo fallo, a las 15:39:58: el monitor bajó y subió su señal de conexión (HPD) y el HDCP se recuperó en 0,9 s. Medición de 15:34 a 15:44: 1 reautenticación en 10 minutos. Detalle en [`evidence/sleep-wake-timeline.txt`](../evidence/sleep-wake-timeline.txt).

Lectura: suspender apaga del todo el convertidor MCDP2920 y lo saca del estado trabado; `reinitialize` de BetterDisplay solo reentrena el enlace y no basta. Es una sola observación: si el bucle vuelve, suspender es lo primero que hay que probar y medir. El usuario todavía ve artefactos sueltos de vez en cuando; la mayoría no deja rastro en los registros, lo que apunta a ruido de señal en el cable o el monitor (paso 3 de abajo) más que a HDCP.

## 6. Qué queda por hacer (requiere manos en el equipo)

Todas son gratis y decisivas. Después de cada una, correr `./scripts/hdcp-check.sh 2` tres veces separadas.

1. **Reinicio en frío, desenchufando todo.** Apagar el Mac (Apagar, no Reiniciar); desconectar el HDMI y desenchufar **el cable de corriente del monitor** del tomacorriente; esperar 60 s o más; volver a enchufar el monitor, prender el Mac y conectar solo la Teros. Arregló un bucle parecido en macOS 27.2.1 (mismo `0xe00002c1` y ritmo de ~1,8 s, pero por USB‑C directo y en otra etapa de HDCP; [note.com](https://note.com/relearningsquare/n/n9025b5a90b7b)).
2. **Menú del monitor.** Buscar HDCP, versión HDMI (1.4/2.0), CEC, "auto source". Cambiar de a uno y medir.
3. **Cambiar el cable HDMI** por uno certificado de 1 m o menos, sin adaptadores ni uniones.
4. **Prueba cruzada de puertos**: Samsung al HDMI del Mac y Teros por USB‑C con adaptador. Si el bucle sigue a la Teros, es el monitor; si el Samsung también hace bucle en el HDMI, es el Mac/convertidor.
5. **Mac sin cargador** (solo batería), con el monitor en otro tomacorriente, para descartar tierra/alimentación.

## 7. Soluciones que no pasan por HDCP

Si las pruebas anteriores no lo resuelven, estas deberían eliminar el problema, si la causa es HDCP, porque el monitor deja de participar en la negociación (no están probadas en este caso). En orden:

1. **Entrada VGA del monitor**, si la tiene (el Teros TE‑1915S, el modelo más parecido, trae HDMI + VGA). Con un **convertidor activo HDMI → VGA** se sigue usando el puerto HDMI del Mac. El HDCP termina en el convertidor y el monitor ya no participa, porque VGA no lleva HDCP. Imagen un poco más suave por ser analógica.
2. **Splitter HDMI 1×2 con alimentación** entre el Mac y el monitor. Es el arreglo medido en el caso más parecido que se encontró, un Mac mini M4 con macOS 26.2 (bucle `CPDesired`/`AuthClose` cada ~2 s → 1 evento en 240 s; [NanoKVM #822](https://github.com/sipeed/NanoKVM/issues/822)). Preferir uno cuyo manual documente "HDCP strip" o salida HDCP 1.4 (por ejemplo Monoprice Blackbird 4K Pro, DIP 4 en «Active»). Los genéricos no lo documentan: comprar con devolución fácil. Los equipos que quitan HDCP pueden estar restringidos por ley en algunos países y no reproducen contenido protegido; revisar la normativa local.
3. **Adaptador DisplayLink** (chip DL‑3xxx/DL‑6xxx real) por USB: no usa HDCP. Costes: CPU, el video protegido deja de reproducirse en todas las pantallas mientras esté activo, y el soporte de DisplayLink Manager para macOS 27 no está verificado.

No funcionan (probado aquí): cambiar resolución, frecuencia o formato de color; reiniciar el enlace por software. No deberían servir (según la investigación, no probado aquí): un EDID personalizado (según el desarrollador de BetterDisplay en [la discusión #2392](https://github.com/waydabber/BetterDisplay/discussions/2392) el EDID no afecta a HDCP, y según la especificación HDCP sobre HDMI la capacidad HDCP se lee del monitor por DDC). No intentarlo: boot-args o desactivar SIP (no se conoce ningún interruptor de HDCP por esa vía y debilita la seguridad del sistema).

## 8. Fuentes principales

- HDCP on DisplayPort Rev 2.2 y HDCP on HDMI Rev 2.2 — Digital Content Protection LLC.
- Hoja de datos MegaChips MCDP2900 (repetidor HDCP 1.4/2.2 hacia HDMI).
- iFixit, identificación de chips del MacBook Pro 14" 2021 (MCDP2920).
- BetterDisplay, discusión #2392: no hay forma por software de desactivar HDCP en Apple Silicon.
- NanoKVM #822, Apple Community, MacRumors y note.com: casos parecidos.

Investigación completa, con cada fuente y su verificación: [`research-synthesis-en.md`](research-synthesis-en.md) y [`research-raw-en.md`](research-raw-en.md).
