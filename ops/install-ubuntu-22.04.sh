#!/usr/bin/env bash
# Instalador de la portada estática. No modifica Pterodactyl, Wings ni Docker.
set -Eeuo pipefail

REPO_URL='https://github.com/jhonretana2002-del/RepuestosLosEnanos-preview.git'
SOURCE_DIR='/opt/repuestoslos-enanos-preview'
WEB_ROOT='/var/www/repuestoslos-enanos'
DOMAIN=''
EMAIL=''
NO_HTTPS=0

say() { printf '[Los Enanos] %s\n' "$*"; }
fail() { printf '[Los Enanos] ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'EOF'
Uso: sudo bash install-ubuntu-22.04.sh --domain repuestos.ejemplo.com --email admin@ejemplo.com
     sudo bash install-ubuntu-22.04.sh --domain repuestos.ejemplo.com --no-https

Instala o actualiza la portada pública en Ubuntu 22.04. Usa un subdominio
exclusivo; no cambia los servicios ni los puertos de Pterodactyl/Minecraft.
--no-https omite Certbot y deja el sitio temporalmente en HTTP.
EOF
}

while (($#)); do
  case "$1" in
    --domain|--email)
      (($# >= 2)) || fail "Falta el valor de $1"
      if [[ $1 == --domain ]]; then DOMAIN=${2,,}; else EMAIL=$2; fi
      shift 2 ;;
    --no-https) NO_HTTPS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) fail "Opción desconocida: $1" ;;
  esac
done

((EUID == 0)) || fail 'Ejecuta el instalador con sudo.'
[[ -r /etc/os-release ]] || fail 'No se pudo identificar el sistema operativo.'
# shellcheck source=/dev/null
source /etc/os-release
[[ ${ID:-} == ubuntu && ${VERSION_ID:-} == 22.04 ]] || fail 'Este instalador está preparado para Ubuntu 22.04.'
[[ -n $DOMAIN && ${#DOMAIN} -le 253 && $DOMAIN =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}$ ]] || fail 'Indica un subdominio válido con --domain.'
if ((NO_HTTPS == 0)); then
  [[ $EMAIL =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]] || fail 'Indica un correo válido con --email, o usa --no-https.'
fi

CONF="/etc/nginx/sites-available/repuestoslos-enanos-${DOMAIN}.conf"
LINK="/etc/nginx/sites-enabled/repuestoslos-enanos-${DOMAIN}.conf"
MANAGED='# Managed by RepuestosLosEnanos installer'

if [[ -e $CONF ]] && ! grep -Fqx "$MANAGED" "$CONF"; then
  fail "Ya existe una configuración ajena en $CONF; no se sobrescribirá."
fi
if [[ -e $LINK && ! -L $LINK ]]; then
  fail "Ya existe una entrada ajena en $LINK; no se sobrescribirá."
fi
if [[ -L $LINK && $(readlink "$LINK") != "$CONF" ]]; then
  fail "El enlace $LINK apunta a otro archivo; no se cambiará."
fi

if command -v nginx >/dev/null 2>&1; then
  if ! systemctl is-active --quiet nginx; then
    fail 'Nginx está instalado pero no activo. Revisa el panel y los puertos antes de continuar.'
  fi
  nginx -t >/dev/null || fail 'La configuración actual de Nginx ya tiene errores; no se modificó.'
else
  if systemctl is-active --quiet apache2 || systemctl is-active --quiet caddy; then
    fail 'Apache o Caddy ya sirve la web. Este instalador no instalará Nginx encima.'
  fi
  if [[ -n $(ss -lntH '( sport = :80 or sport = :443 )') ]]; then
    fail 'Los puertos 80/443 ya están ocupados por otro servicio.'
  fi
  if [[ -d /var/www/pterodactyl ]]; then
    fail 'Se encontró un panel Pterodactyl, pero no Nginx activo. Identifica su servidor web antes de continuar.'
  fi
fi

if [[ ! -e $CONF ]] && command -v nginx >/dev/null 2>&1; then
  if nginx -T 2>/dev/null | grep -F "server_name $DOMAIN" >/dev/null; then
    fail "El dominio $DOMAIN ya figura en otra configuración de Nginx."
  fi
fi

if ((NO_HTTPS == 0)) && ! getent ahostsv4 "$DOMAIN" >/dev/null; then
  fail "El dominio $DOMAIN aún no resuelve a una IPv4. Crea primero el registro DNS A."
fi

say 'Instalando dependencias necesarias...'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y git rsync
if ! command -v nginx >/dev/null 2>&1; then
  apt-get install -y nginx
  systemctl is-active --quiet nginx || fail 'Nginx no pudo iniciar.'
fi

say 'Obteniendo la última versión de la portada pública...'
if [[ -e $SOURCE_DIR && ! -d $SOURCE_DIR/.git ]]; then
  fail "$SOURCE_DIR existe y no es el repositorio esperado."
fi
if [[ -d $SOURCE_DIR/.git ]]; then
  [[ $(git -C "$SOURCE_DIR" remote get-url origin) == "$REPO_URL" ]] || fail 'La copia local apunta a otro repositorio.'
  [[ -z $(git -C "$SOURCE_DIR" status --porcelain) ]] || fail 'La copia local tiene modificaciones; no se sobrescribirá.'
  git -C "$SOURCE_DIR" pull --ff-only
else
  git clone --depth 1 --branch main "$REPO_URL" "$SOURCE_DIR"
fi
[[ -f $SOURCE_DIR/index.html && -f $SOURCE_DIR/styles.css && -f $SOURCE_DIR/script.js ]] || fail 'La copia descargada no contiene la portada completa.'

[[ ! -L $WEB_ROOT ]] || fail "$WEB_ROOT es un enlace simbólico; no se publicará allí."
if [[ -d $WEB_ROOT && ! -f $WEB_ROOT/.los-enanos-managed ]]; then
  [[ -z $(find "$WEB_ROOT" -mindepth 1 -maxdepth 1 -print -quit) ]] || fail "$WEB_ROOT contiene archivos ajenos; no se borrarán."
fi
install -d -m 755 "$WEB_ROOT"
rsync -a --delete \
  --exclude='.git/' --exclude='README.md' --exclude='.nojekyll' --exclude='ops/' \
  --exclude='.los-enanos-managed' \
  "$SOURCE_DIR/" "$WEB_ROOT/"
touch "$WEB_ROOT/.los-enanos-managed"
chmod -R a+rX "$WEB_ROOT"

say 'Añadiendo únicamente el sitio de este subdominio a Nginx...'
created_conf=0
created_link=0
if [[ ! -e $CONF ]]; then
  cat >"$CONF" <<EOF
$MANAGED
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN;
    root $WEB_ROOT;
    index index.html;

    location / {
        try_files \$uri \$uri/ =404;
    }
}
EOF
  created_conf=1
fi
if [[ ! -L $LINK ]]; then
  ln -s "$CONF" "$LINK"
  created_link=1
fi
if ! nginx -t; then
  ((created_link == 0)) || rm -f -- "$LINK"
  ((created_conf == 0)) || rm -f -- "$CONF"
  fail 'Nginx rechazó el nuevo sitio. Se retiraron únicamente los archivos creados por este instalador.'
fi
if ! systemctl reload nginx; then
  ((created_link == 0)) || rm -f -- "$LINK"
  ((created_conf == 0)) || rm -f -- "$CONF"
  systemctl reload nginx || true
  fail 'Nginx no pudo recargar. Se retiró el sitio nuevo y se intentó restaurar la configuración anterior.'
fi

if command -v ufw >/dev/null 2>&1 && ufw status | grep -q 'Status: active'; then
  say 'Permitiendo HTTP y HTTPS en UFW sin cambiar otras reglas...'
  ufw allow 80/tcp
  ufw allow 443/tcp
fi

if ((NO_HTTPS == 1)); then
  say "Sitio instalado en HTTP: http://$DOMAIN/"
  say 'Configura HTTPS antes de usar formularios o datos de clientes.'
  exit 0
fi

if command -v certbot >/dev/null 2>&1; then
  CERTBOT=$(command -v certbot)
else
  say 'Instalando Certbot según el método snap recomendado...'
  apt-get install -y snapd
  if ! snap list certbot >/dev/null 2>&1; then snap install --classic certbot; fi
  CERTBOT='/snap/bin/certbot'
fi
if ! "$CERTBOT" plugins 2>/dev/null | grep -qi nginx; then
  if [[ $CERTBOT == /usr/bin/certbot ]]; then
    apt-get install -y python3-certbot-nginx
  fi
  "$CERTBOT" plugins 2>/dev/null | grep -qi nginx || fail 'Certbot no tiene el plugin de Nginx. El sitio HTTP quedó disponible.'
fi

if ! nginx -T 2>/dev/null | grep -F "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" >/dev/null; then
  say 'Solicitando el certificado e instalando HTTPS...'
  "$CERTBOT" --nginx --non-interactive --agree-tos --email "$EMAIL" --redirect -d "$DOMAIN" || \
    fail 'No se pudo activar HTTPS. El sitio HTTP quedó disponible; revisa DNS y los puertos 80/443.'
fi
nginx -t >/dev/null || fail 'Revisa la configuración final de Nginx.'
say "Instalación terminada: https://$DOMAIN/"
say 'Si OVHcloud usa Edge Network Firewall, confirma allí el acceso a 80/443.'
