---
title: "MacBook Pro HDMI flicker, artifacts and blackouts — HDCP 2.2 loop on Apple Silicon"
description: "Why an external HDMI monitor glitches, flashes white and goes black every few seconds on an Apple Silicon Mac, how to confirm it from the logs, and what to try, in order, to fix it."
---

# MacBook Pro HDMI: monitor flickers, glitches and goes black every few seconds

**Is this you?** Apple silicon Mac, monitor on the Mac's own HDMI port, flashes, artifacts or black every couple of seconds. Open Terminal and run:

```bash
curl -fsSLO https://raw.githubusercontent.com/BclayDrius/mac-hdmi-hdcp-flicker-fix/master/scripts/hdcp-check.sh && zsh hdcp-check.sh 2
```

About 30 `reauth` per minute on `/HDMI` = an HDCP re-authentication loop between the Mac's built-in HDMI converter and the monitor. What to try, in order: sleep and wake the Mac (this broke the loop here) → full power cycle (monitor unplugged from the wall 60 s) → monitor menu HDCP/CEC → short certified cable → port swap test → VGA input via an active HDMI→VGA converter, an HDCP-stripping splitter, or DisplayLink.

**¿Es tu caso?** Mac con chip Apple, monitor en el HDMI del Mac, parpadeos o negros cada pocos segundos. Corre el comando de arriba en Terminal: unos 30 `reauth` por minuto en `/HDMI` es un bucle de reautenticación HDCP. Qué probar, en orden: suspender y despertar el Mac (aquí cortó el bucle) → reinicio en frío (monitor desenchufado 60 s) → menú del monitor → cable certificado corto → prueba cruzada → entrada VGA con convertidor activo, splitter que quite HDCP o DisplayLink.

- **Español:** [Mi monitor HDMI parpadea y se va a negro en el MacBook Pro: era HDCP](post-es.md) · [Reporte técnico](REPORTE.md)
- **English:** [External monitor on MacBook Pro HDMI flickers and goes black: it's HDCP](post-en.md)
- Script and source / script y código: [github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix](https://github.com/BclayDrius/mac-hdmi-hdcp-flicker-fix)
- Research with sources / investigación con fuentes: [synthesis](research-synthesis-en.md) · [findings and verdicts](research-raw-en.md)
