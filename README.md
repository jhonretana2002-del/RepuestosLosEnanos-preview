# Vista previa de Motopartes Los Enanos

Portada de demostración. Los artículos e imágenes son ilustrativos y no representan inventario ni promociones confirmados.

Origen: commit 311bb5f del proyecto de desarrollo.

## Instalación en Ubuntu 22.04

El script [`ops/install-ubuntu-22.04.sh`](ops/install-ubuntu-22.04.sh) instala o actualiza esta portada estática en un subdominio servido por Nginx. Requiere un dominio que apunte al servidor y un correo para HTTPS. Antes de ejecutarlo con `sudo`, revisar sus comprobaciones y sustituir los valores de ejemplo:

```bash
curl -fsSL https://raw.githubusercontent.com/jhonretana2002-del/RepuestosLosEnanos-preview/main/ops/install-ubuntu-22.04.sh -o /tmp/install-los-enanos.sh && sudo bash /tmp/install-los-enanos.sh --domain repuestos.ejemplo.com --email admin@ejemplo.com
```

El instalador se detiene si encuentra un servidor web incompatible o una configuración de Nginx con el mismo dominio; no modifica Pterodactyl ni Minecraft.

