# SOS Vision — Netlify + servidor Android local

O painel React continua hospedado no Netlify; o celular Android recebe os
quadros e executa o backend na rede local:

- `backend/`: FastAPI, OpenCV, MediaPipe e alertas em SQLite no celular.
- `alert-buddy-tech-main/`: painel React hospedado no Netlify (Vite local é fallback).
- `src/`: firmware PlatformIO para ESP32-S3 N16R8 + OV5640.

Esse modo não usa Render, túnel ou Supabase. O Netlify entrega somente os
arquivos do painel; ele não recebe nem analisa os quadros. O painel deve ser
aberto no próprio Android, onde acessa a API pelo endereço loopback
`127.0.0.1`. O Chrome pode pedir permissão de acesso à rede local; aceite para
o vídeo, o status e o botão de controle funcionarem. Em outro computador,
`127.0.0.1` apontaria para esse computador, não para o telefone.

Os alertas ficam no SQLite do telefone e notificações externas ficam
desativadas. A ESP32 mantém o preview local da placa mesmo quando o botão do
painel pausa o envio dos quadros e o reconhecimento.

## Preparar o Android

1. Instale Termux de uma fonte oficial (F-Droid ou GitHub), abra-o e instale
   Debian dentro do Termux:

   ```sh
   pkg update
   pkg install proot-distro
   proot-distro install debian
   proot-distro login debian
   ```

2. No Debian, instale Python, Node.js e Git. O Vite atual requer Node.js 20.19
   ou superior:

   ```sh
   apt update
   apt install -y git python3 python3-pip python3-venv nodejs npm
   node --version
   ```

3. Coloque o projeto na pasta pessoal do Debian (por `git clone` ou copiando os
   arquivos) e instale as dependências:

   ```sh
   cd ESP32Camera
   python3 -m venv .venv
   . .venv/bin/activate
   pip install -r requirements-android.txt
   cd alert-buddy-tech-main
   npm ci
   cd ..
   ```

   O backend Android usa os wheels Linux ARM64 do MediaPipe/OpenCV; por isso
   requer Debian ARM64 dentro do PRoot, não o Python Android nativo do Termux.

4. No Termux, crie o hotspot do celular e conecte a ESP32 a ele. Grave o perfil
   local do firmware com uma URL que use o gateway mostrado no monitor serial
   (`Gateway da rede`):

   ```cpp
   #define SOS_API_URL "http://<GATEWAY-DO-CELULAR>:8001/api/camera/frame"
   #define SOS_CAMERA_TOKEN "local-dev-camera-token"
   ```

   Mantenha o SSID e a senha do hotspot em `include/secrets.h`. Compile e grave
   pelo PlatformIO no computador:

   ```powershell
   pio run -e esp32-s3-local -t upload
   ```

5. De volta ao Debian no Termux, inicie o backend:

   ```sh
   cd ESP32Camera
   bash phone-server.sh
   ```

   O backend estará em `http://127.0.0.1:8001`; `/api/health` deve indicar
   `mode: local`. Configure e publique o painel Netlify com:

   ```text
   VITE_API_URL=http://127.0.0.1:8001
   VITE_LOCAL_API_MODE=true
   ```

   Abra a URL do Netlify no navegador do próprio Android e permita o acesso à
   rede local se solicitado. Confirme no serial da ESP32 `WebSocket persistente
   conectado` e `Frame enviado pelo WebSocket`. Se o navegador não permitir
   esse acesso, use o painel Vite local em
   `http://127.0.0.1:5173/central` como alternativa.

Desative a otimização de bateria do Termux nas configurações do Android e
mantenha o celular ligado e conectado ao hotspot. A suspensão do Termux ou o
desligamento do hotspot interrompe o servidor. Não exponha as portas locais à
internet; esse modo usa HTTP na rede local. Configure o `VITE_API_URL` do
Netlify somente para loopback e não para o IP do hotspot: assim o endereço só
funciona no próprio celular e não publica a API na internet.

## Testar localmente no computador

Com Python, as dependências do projeto, Node.js e `npm install` já configurados em `alert-buddy-tech-main`, inicie o ambiente local:

```powershell
powershell -ExecutionPolicy Bypass -File .\dev-local.ps1
```

O script abre o FastAPI e o painel em janelas separadas. Acesse `http://localhost:5173/central`; a API e a documentação ficam em `http://localhost:8001` e `http://localhost:8001/docs`. O backend usa SQLite em `backend/local_alertas.sqlite3`, não requer credenciais do Supabase e mantém os alertas locais entre reinicializações. `MODO_TESTE` desativa notificações externas.

Para testar a OV5640 e o transporte WebSocket diretamente contra o backend local, conecte o computador e a ESP32 à mesma rede Wi-Fi. No `include/secrets.h` já existente, configure a URL `http://<IPv4-do-computador>:8001/api/camera/frame` usando o endereço mostrado por `ipconfig` (não use `localhost`, que apontaria para a própria ESP32) e o token local impresso pelo script. Se o Windows Firewall perguntar, permita a porta 8001 na rede privada. Compile com `pio run -e esp32-s3-local` e grave com `pio run -e esp32-s3-local -t upload`. Esse perfil habilita HTTP/WS sem TLS somente para desenvolvimento; o firmware deriva `/api/camera/ws` da URL configurada. No serial, espere `WebSocket persistente conectado` e `Frame enviado pelo WebSocket`; uma resposta 403/404 indica que o backend local não está usando a versão atual. O perfil normal `esp32-s3` continua exigindo HTTPS/WSS. Se voltar ao modo de produção em nuvem, restaure a URL HTTPS e o token de produção antes de compilar. Para parar os serviços, pressione Ctrl+C nas janelas do backend e do frontend.

O guia antigo de publicação em nuvem está em [DEPLOY_PARA_ENVIAR.md](DEPLOY_PARA_ENVIAR.md), mas não é usado pelo modo Android local. Para firmware HTTPS de produção, use `pio run -e esp32-s3`; o perfil local da ESP32 deve ser usado com o servidor do celular.

Nunca publique `include/secrets.h`, arquivos `.env` ou chaves privadas.
