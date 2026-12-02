# Monera.run — Despliegue en la nube

## 1. Introducción

Monera.run pertenece al género Arcade, específicamente al subgénero Deathmatch, en el cual todos los jugadores compiten entre sí con el objetivo de conseguir la mayor cantidad de puntos posible. La dinámica principal estará basada en la competencia constante entre los participantes, quienes deberán enfrentarse a otros jugadores para incrementar su puntuación y mantenerse en las primeras posiciones de la partida durante el mayor tiempo posible.

La partida se desarrolla dentro de un ecosistema microscópico en el que cada participante comienza siendo una de las bacterias más débiles, teniendo como objetivo crecer y convertirse en una bacteria superior.
Para lograrlo, los jugadores deberán enfrentarse a otros participantes y derrotarlos para acumular puntos. También tendrán la posibilidad de aumentar su puntuación mediante la absorción de nutrientes que estarán distribuidos por el mapa.

Conforme se alcance una determinada cantidad de puntos, el jugador podrá elegir entre diferentes opciones de evolución, las cuales permitirán mejorar las estadísticas de su bacteria o adquirir nuevas armas. Estas mejoras serán importantes para enfrentarse a enemigos de mayor tamaño y capacidad.

De esta manera, los jugadores deberán aprovechar correctamente sus habilidades y las características de sus evoluciones para derrotar a sus oponentes, conseguir puntos con mayor rapidez y alcanzar las posiciones más altas de la partida.

En cuanto al documento README, este documento explica cómo desplegar **Monera.run** en un servidor Linux con Ubuntu, utilizando una arquitectura ARM64. El procedimiento está pensado para Oracle Cloud Infrastructure (OCI), pero también puede aplicarse en otros proveedores de servicios en la nube o servidores que utilicen una versión compatible de Ubuntu.

Integrantes:
- Lenin Ricardo Castro Montoya 23060078
- Hans Fraustro Flor 23060571
- Reynaldo Daniel Leyva Angulo 23060056

El despliegue contempla tres componentes principales:

- **Servidor de juego:** ejecutable dedicado de Godot exportado para Linux ARM64.
- **API de ranking y cuentas:** aplicación desarrollada en Python que utiliza SQLite para almacenar usuarios, sesiones y puntuaciones.
- **Cliente web:** exportación HTML5 de Godot que permite acceder al juego desde un navegador.

Para permitir el acceso público se utiliza Caddy como servidor web y proxy inverso, encargado de gestionar las conexiones HTTPS.

## 2. Estructura del repositorio

El repositorio contiene únicamente las exportaciones del juego y los archivos necesarios para ejecutar la API.

```text
Monera.run/
│
├── server/
│   ├── MoneraServer.arm64
│   ├── MoneraServer.pck
│   └── MoneraServer.sh
│
├── ranking_server/
│   ├── monera_rank_api.py
│   └── accounts.py
│
└── web/
    ├── index.html
    └── archivos de la exportación web
```

**Descripción de las carpetas:**

- `server/`: contiene el servidor dedicado de Godot exportado para sistemas Linux ARM64.
- `ranking_server/`: contiene la API de Python y el módulo de administración de cuentas.
- `web/`: contiene los archivos generados al exportar el juego para navegadores web mediante HTML5.

La base de datos SQLite se genera automáticamente al iniciar la API, por lo que no es necesario incluirla en el repositorio.

Tampoco es necesario subir al repositorio los archivos de configuración de Ubuntu, Caddy o systemd, ya que estos se crean directamente en el servidor durante el despliegue.

## 3. Requisitos del servidor

Para realizar el despliegue se necesita:

- Ubuntu 24.04 LTS o una versión compatible.
- Arquitectura ARM64 (`aarch64`) para utilizar la exportación del servidor incluida.
- Acceso SSH con permisos de administración mediante `sudo`.
- Una dirección IPv4 pública.
- Acceso a Internet para instalar dependencias y descargar certificados.
- Los puertos 80 y 443 disponibles para las conexiones web.

En Oracle Cloud se recomienda utilizar una instancia con dirección IP pública reservada para evitar que el dominio deje de apuntar al servidor si cambia su dirección.

### 3.1. Verificar el sistema

Conectarse a la instancia mediante SSH 
```bash 
ssh -i RUTA_LLAVE_PUBLICA ubuntu@IP_UBUNTU
```
 y ejecutar:

```bash
uname -m
lsb_release -a
```

La arquitectura esperada es:

```text
aarch64
```

## 4. Preparación del entorno

### 4.1. Actualizar Ubuntu

Actualizar los paquetes del sistema:

```bash
sudo apt update
sudo apt upgrade -y
```

### 4.2. Instalar las dependencias

Instalar Python, herramientas de administración y Caddy:

```bash
sudo apt install -y \
python3 \
python3-venv \
python3-pip \
curl \
wget \
unzip \
ca-certificates \
caddy
```

La API utiliza exclusivamente bibliotecas estándar de Python, por lo que no necesita frameworks ni dependencias externas.

### 4.3. Crear el usuario del servidor

Para ejecutar los servicios de Monera.run de manera independiente del usuario principal de Ubuntu, crear un usuario de sistema:

```bash
sudo useradd --system \
--create-home \
--home-dir /opt/monera \
--shell /usr/sbin/nologin monera
```

### 4.4. Crear los directorios

Preparar la estructura donde se alojarán los componentes:

```bash
sudo mkdir -p /opt/monera/server
sudo mkdir -p /opt/monera/web
sudo mkdir -p /opt/monera/ranking_server

sudo chown -R monera:monera /opt/monera
sudo chmod -R 755 /opt/monera
```

La ruta `/opt/monera/` será el directorio principal de instalación.

## 5. Subir los archivos del repositorio

Clonar el repositorio en el servidor. Sustituir la dirección de ejemplo por la URL real:

```bash
git clone https://github.com/lenin-ux/monera_game /tmp/Monera.run
```

Copiar las tres carpetas a sus directorios correspondientes:

```bash
sudo cp -a /tmp/Monera.run/server/. /opt/monera/server/
sudo cp -a /tmp/Monera.run/web/. /opt/monera/web/
sudo cp -a /tmp/Monera.run/ranking_server/. /opt/monera/ranking_server/
```

Asignar los permisos:

```bash
sudo chown -R monera:monera /opt/monera

sudo chmod +x /opt/monera/server/MoneraServer.arm64
sudo chmod +x /opt/monera/server/MoneraServer.sh
```

Verificar los archivos:

```bash
ls -lah /opt/monera/server/
ls -lah /opt/monera/web/
ls -lah /opt/monera/ranking_server/
```

## 6. Configuración de la API

### 6.1. Crear el entorno virtual

Crear un entorno virtual de Python dentro del directorio de la API:

```bash
sudo -u monera python3 -m venv /opt/monera/ranking_server/venv
```


### 6.2. Configurar la dirección de escucha

Abrir el archivo:

```bash
sudo nano /opt/monera/ranking_server/monera_rank_api.py
```

Modificar la dirección de escucha:

```python
HOST = "127.0.0.1"
PORT = 9081
```

La dirección `127.0.0.1` permite que la API reciba conexiones locales. Las solicitudes externas se gestionarán mediante Caddy, evitando exponer directamente el puerto de la API a Internet.

### 6.3. Crear el servicio de la API

Crear el archivo:

```bash
sudo nano /etc/systemd/system/monera-api.service
```

Agregar:

```ini
[Unit]
Description=Monera.run - API de Ranking y Cuentas
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=monera
Group=monera
WorkingDirectory=/opt/monera/ranking_server
ExecStart=/opt/monera/ranking_server/venv/bin/python /opt/monera/ranking_server/monera_rank_api.py
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
```

Guardar y ejecutar:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now monera-api
```

### 6.4. Comprobar la API

Consultar el estado:

```bash
sudo systemctl status monera-api
```

Consultar el ranking desde el propio servidor:

```bash
curl http://127.0.0.1:9081/leaderboard
```

La API debe responder con un objeto JSON similar a:

```json
{
  "entries": []
}
```

La base de datos `monera_scores.db` se crea automáticamente junto a `monera_rank_api.py` cuando se inicia la aplicación.

### 6.5. Endpoints disponibles

| Método | Endpoint | Función |
|---|---|---|
| GET | `/leaderboard` | Consultar las diez mejores puntuaciones. |
| POST | `/result` | Registrar una puntuación desde el servidor local. |
| POST | `/register` | Registrar una cuenta de jugador. |
| POST | `/login` | Iniciar sesión. |
| POST | `/session` | Validar un código de sesión. |

El endpoint `/result` solamente acepta solicitudes procedentes de localhost, evitando que los clientes remotos puedan enviar directamente sus propias puntuaciones.

## 7. Configuración del servidor dedicado Godot

El servidor dedicado es el proceso encargado de mantener la partida multijugador y gestionar la comunicación entre los jugadores.

### 7.1. Verificar la exportación

Comprobar que el ejecutable corresponda a ARM64:

```bash
file /opt/monera/server/MoneraServer.arm64
```

Comprobar también los permisos:

```bash
ls -lah /opt/monera/server/
```

### 7.2. Crear el servicio del servidor

Crear el archivo:

```bash
sudo nano /etc/systemd/system/monera-game.service
```

Agregar:

```ini
[Unit]
Description=Monera.run Godot Dedicated Server
Wants=network-online.target monera-api.service
After=network-online.target monera-api.service

[Service]
Type=simple
User=monera
Group=monera
WorkingDirectory=/opt/monera/server
ExecStart=/opt/monera/server/MoneraServer.sh --headless -- --server
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

Este servicio utiliza el script de ejecución incluido en la exportación y los argumentos empleados para iniciar el servidor dedicado sin interfaz gráfica.

**Importante:** el script, el ejecutable y los argumentos deben corresponder a la exportación y configuración del proyecto Godot. Si se modifica el nombre del ejecutable o la forma de iniciar el servidor, también debe actualizarse `ExecStart`.

### 7.3. Habilitar el servicio

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now monera-game
```

Consultar su estado:

```bash
sudo systemctl status monera-game
```

Consultar los registros:

```bash
sudo journalctl -u monera-game -f
```

Si el servicio falla, revisar especialmente la ruta del ejecutable, los permisos, la arquitectura y los argumentos de inicio.

## 8. Configuración de Caddy y HTTPS

Caddy funciona como servidor web y proxy inverso. Su función es recibir las solicitudes de los navegadores y dirigirlas al componente correspondiente.

En este despliegue se utilizan tres rutas:

- `/`: entrega los archivos del juego web.
- `/api/*`: dirige las solicitudes hacia la API de Python.
- `/ws`: dirige las conexiones WebSocket hacia el servidor dedicado.

La ruta `/ws` presupone que el servidor Godot está configurado para aceptar conexiones WebSocket en el endpoint correspondiente.

### 8.1. Configurar el dominio sslip.io

Para evitar tener que contratar un dominio propio durante las pruebas, se puede utilizar `sslip.io`.

Este servicio permite generar un dominio a partir de una dirección IP pública.

Por ejemplo, si la dirección IP pública fuera:

```text
129.146.24.42
```

El dominio sería:

```text
129-146-24-42.sslip.io "Sustituyendo el guión - en lugar de los puntos ."
```

Se debe sustituir el ejemplo por la dirección IP pública real de la instancia.

### 8.2. Configurar Caddy

Abrir el archivo:

```bash
sudo nano /etc/caddy/Caddyfile
```

Agregar la siguiente configuración, sustituyendo el dominio:

```caddy
DOMINIO.sslip.io {
    handle /ws {
        rewrite * /
        reverse_proxy 127.0.0.1:9080
    }

    handle_path /api/* {
        reverse_proxy 127.0.0.1:9081
    }

    handle {
        root * /opt/monera/web
        encode gzip
        file_server
    }
}
```

La directiva `handle_path` elimina el prefijo `/api` antes de enviar la solicitud a Python. Por ejemplo:

```text
https://DOMINIO/api/leaderboard
```

Se convierte internamente en:

```text
http://127.0.0.1:9081/leaderboard
```

La ruta `/ws` permite que Caddy gestione el proxy de las conexiones WebSocket.

La carpeta `/opt/monera/web` contiene la exportación HTML5 que se entrega a los navegadores.

### 8.3. Iniciar Caddy

Validar la configuración:

```bash
sudo caddy validate --config /etc/caddy/Caddyfile
```

Habilitar e iniciar el servicio:

```bash
sudo systemctl enable --now caddy
sudo systemctl restart caddy
```

Consultar su estado:

```bash
sudo systemctl status caddy
```

Caddy obtiene y renueva automáticamente los certificados TLS cuando el dominio apunta correctamente al servidor y los puertos necesarios son accesibles.

## 9. Configuración de red en Oracle Cloud

Para permitir el acceso público al juego es necesario configurar las reglas de entrada de la red virtual de Oracle Cloud.

En la configuración de la VCN, revisar las reglas de seguridad de la instancia y permitir:

| Protocolo | Puerto | Origen | Función |
|---|---:|---|---|
| TCP | 22 | IP autorizada | Acceso SSH. |
| TCP | 80 | `0.0.0.0/0` | HTTP y validación de certificados. |
| TCP | 443 | `0.0.0.0/0` | Acceso HTTPS y WebSocket seguro. |

En esta arquitectura, los puertos 9080 y 9081 permanecen privados, porque las solicitudes web pasan por Caddy.

El puerto 9080 solamente debe publicarse si el protocolo real del servidor de juego requiere conexiones directas que no puedan pasar por el proxy WebSocket. Si se utiliza otro transporte, como ENet, será necesario configurar su puerto y protocolo correspondientes en Oracle Cloud y en el firewall.

No se recomienda exponer el puerto 9081 de la API directamente a Internet.

## 10. Comprobaciones finales

Una vez configurados los componentes, realizar las siguientes pruebas.

### 10.1. Comprobar los servicios

```bash
sudo systemctl status monera-api
sudo systemctl status monera-game
sudo systemctl status caddy
```

Los tres servicios deben aparecer activos.

### 10.2. Comprobar los puertos locales

```bash
sudo ss -ltnup
```

Verificar que los procesos estén escuchando en los puertos configurados.

### 10.3. Comprobar la API local

```bash
curl http://127.0.0.1:9081/leaderboard
```

### 10.4. Comprobar la API desde Internet

Abrir en un navegador:

```text
https://DOMINIO/api/leaderboard
```

Debe mostrarse una respuesta JSON con las puntuaciones registradas.

### 10.5. Comprobar el juego

Abrir:

```text
https://DOMINIO
```

Verificar:

1. Que la página del juego cargue correctamente.
2. Que los recursos de la exportación web se descarguen sin errores.
3. Que los jugadores puedan registrarse e iniciar sesión.
4. Que se puedan validar las sesiones.
5. Que el servidor dedicado permita entrar a las partidas.
6. Que las puntuaciones se registren correctamente.
7. Que la clasificación histórica muestre los resultados.

## 11. Administración y mantenimiento

Los siguientes comandos permiten administrar los servicios después del despliegue.

**Reiniciar servicios:**

```bash
sudo systemctl restart monera-api
sudo systemctl restart monera-game
sudo systemctl restart caddy
```

**Consultar registros:**

```bash
sudo journalctl -u monera-api -f
sudo journalctl -u monera-game -f
sudo journalctl -u caddy -f
```

**Detener servicios:**

```bash
sudo systemctl stop monera-api
sudo systemctl stop monera-game
sudo systemctl stop caddy
```

**Consultar estados:**

```bash
systemctl is-active monera-api
systemctl is-active monera-game
systemctl is-active caddy
```

## 12. Consideraciones finales

El despliegue de Monera.run separa las responsabilidades del sistema en tres componentes: el cliente web, el servidor dedicado y la API de administración de cuentas y puntuaciones.

Esta organización permite mantener cada servicio de manera independiente y facilita la actualización de las exportaciones sin tener que reconstruir toda la infraestructura.

Aunque el procedimiento está documentado utilizando Oracle Cloud Infrastructure, no depende exclusivamente de ese proveedor. Puede reproducirse en otros servicios de nube, máquinas virtuales o servidores físicos que dispongan de Ubuntu y cumplan los requisitos de arquitectura y conectividad.

La exportación del servidor incluida en este repositorio está destinada a ARM64. Para utilizarla en una máquina x86_64 sería necesario generar una exportación compatible con esa arquitectura.

**Tecnologías utilizadas:**

- Godot Engine 4.7.2.
- Python 3.
- SQLite.
- Ubuntu Server 24.04 LTS.
- Linux ARM64.
- Caddy.
- systemd.
- HTTPS/TLS.
- sslip.io.
- Oracle Cloud Infrastructure (o cualquier infraestructura compatible con Ubuntu).

**Controles de Monera.run**

- W, A, S, D: Mover al personaje.
- Clic derecho: Seleccionar y disparar el arma.
- E: Evolucionar al siguiente nivel.
- ESC: Menú del juego.
