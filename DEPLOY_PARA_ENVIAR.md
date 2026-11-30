# SOS Vision — guia para configurar Render, Netlify e ESP32

> Este é o guia legado de nuvem. Para o uso atual com o Android como servidor local, siga o [README principal](README.md); não é necessário publicar no Render ou Netlify.

Este arquivo descreve como publicar a versão que está no projeto. **Não contém credenciais.** Não envie senhas, tokens ou chaves privadas por mensagem, commit ou arquivo compartilhado.

## O que vai em cada serviço

| Serviço | Pasta/arquivo neste projeto | O que hospeda |
|---|---|---|
| Render | raiz do projeto: `render.yaml`, `requirements.txt`, `backend/app.py` | API FastAPI, MediaPipe/OpenCV e entrega das notificações |
| Netlify | pasta `alert-buddy-tech-main`: `netlify.toml` | painel web React |
| Supabase | `alert-buddy-tech-main/supabase/migrations/` | banco persistente dos alertas |
| ESP32 | `src/main.cpp`, `include/secrets.example.h` | captura da OV5640 e envio de JPEG |

O firmware envia cada JPEG por WebSocket seguro (`wss://<URL-DO-RENDER>/api/camera/ws`) com `Authorization: Bearer <CAMERA_TOKEN>`. Se o WebSocket estiver indisponível, usa o POST compatível em `/api/camera/frame`. A URL configurada no firmware continua terminando em `/api/camera/frame`; ele deriva o caminho do WebSocket automaticamente. O painel consulta `https://<URL-DO-RENDER>/api/alertas` e o status em `/api/health` e `/api/camera/status`.

## Teste local sem publicar

Execute `powershell -ExecutionPolicy Bypass -File .\dev-local.ps1` na raiz. O script abre o backend e o painel em janelas separadas; acesse `http://localhost:5173/central`. O modo local usa `backend/local_alertas.sqlite3` para os alertas e `MODO_TESTE=true`, portanto não grava no Supabase nem envia notificações externas. As alterações no código local não exigem deploy.

Para testar o fluxo completo, inclusive WebSocket, envie quadros da ESP32 para o backend local. Deixe computador e placa na mesma rede Wi-Fi e obtenha o IPv4 do computador com `ipconfig`. Edite o `include/secrets.h` local, sem sobrescrever seu SSID/senha; não use `localhost` na URL da placa:

```cpp
#define SOS_API_URL "http://<IPV4-DO-COMPUTADOR>:8001/api/camera/frame"
#define SOS_CAMERA_TOKEN "local-dev-camera-token"
```

O token acima é o padrão do script; se iniciar com `-CameraToken`, use o mesmo valor no firmware. Compile e grave com `pio run -e esp32-s3-local` e `pio run -e esp32-s3-local -t upload`. Esse perfil habilita HTTP/WS sem TLS exclusivamente para desenvolvimento; o firmware deriva `/api/camera/ws` da URL acima e envia os frames ao backend local, sem usar o Render. No serial, confirme `WebSocket persistente conectado` e `Frame enviado pelo WebSocket`. Se vir 403/404, confirme que iniciou o backend com `dev-local.ps1` e que está usando a mesma versão do código. O perfil normal `esp32-s3` mantém HTTPS/WSS obrigatório. Antes de voltar à produção, restaure a URL HTTPS do Render e o token real.

## 1. Publique primeiro o backend no Render

1. Envie o projeto completo para um repositório GitHub privado ou público. A raiz do repositório precisa conter `render.yaml`, `requirements.txt`, `backend/`, `gesture_detection.py`, `boards/`, `src/` e `platformio.ini`.
2. No Render, escolha **New → Blueprint** e conecte esse repositório. O Blueprint encontrado é o `render.yaml` na raiz.
3. Configure as variáveis solicitadas:

| Variável Render | Valor |
|---|---|
| `CAMERA_TOKEN` | segredo aleatório gerado para a câmera |
| `SUPABASE_URL` | URL do projeto Supabase, formato `https://....supabase.co` |
| `SUPABASE_SERVICE_ROLE_KEY` | chave privada de serviço do Supabase; somente no Render |
| `ALLOWED_ORIGINS` | origem exata do site, padrão `https://sosalerta.netlify.app`; o launcher local configura suas origens no backend local, sem alterar esta variável de produção |
| `CALLMEBOT_PHONE` | opcional; telefone em formato internacional |
| `CALLMEBOT_APIKEY` | opcional; chave do CallMeBot |
| `TELEGRAM_BOT_TOKEN` | opcional; token do bot do Telegram, mantido somente no Render |
| `TELEGRAM_CHAT_ID` | opcional; ID do usuário/grupo que receberá a notificação |
| `MODO_TESTE` | `true` para não enviar WhatsApp nem Telegram durante os testes; depois, `false` |

CallMeBot/WhatsApp permanece compatível. Quando as duas variáveis do Telegram estiverem configuradas, cada alerta persistido também envia foto e legenda para o Telegram. Crie o bot com o BotFather, inicie uma conversa com ele ou adicione-o ao grupo e configure o chat ID. Nunca coloque o token do bot no Netlify, firmware ou GitHub.

O Render cria o serviço `sos-vision-api` e atribui uma URL, por exemplo `https://sos-vision-api.onrender.com`. **Use a URL realmente mostrada no painel Render; o exemplo não é seu endereço.** O serviço deve responder em `/api/health`.

Para gerar um token aleatório no PowerShell:

```powershell
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
[Convert]::ToBase64String($bytes)
```

Guarde o token num gerenciador de senhas; ele será usado no Render e no arquivo local da câmera. Não o coloque no frontend.

## 2. Configure o banco persistente Supabase

1. Crie ou escolha um projeto Supabase.
2. No SQL Editor, execute, nesta ordem:
   - `alert-buddy-tech-main/supabase/migrations/001_create_alertas_table.sql`
   - `alert-buddy-tech-main/supabase/migrations/002_add_snapshot_field.sql`
3. Copie a URL do projeto e a **service role key** para as variáveis privadas do Render acima.
4. Copie a URL e a chave **anon/public** para as variáveis do Netlify abaixo.

Não use a service role key no Netlify, no browser ou no ESP32. O Postgres do Supabase mantém os alertas após reinicializações do Render.

## 3. Publique o painel no Netlify

1. Crie um site importando o mesmo repositório GitHub.
2. Defina **Base directory** como `alert-buddy-tech-main`. Build command: `npm run build`. Publish directory: `dist`. O arquivo `alert-buddy-tech-main/netlify.toml` contém o build e o preset Netlify.
3. Cadastre estas variáveis no Netlify:

| Variável Netlify | Valor |
|---|---|
| `VITE_API_URL` | URL base do Render, sem barra final e sem `/api`; ex. `https://sos-vision-api.onrender.com` |
| `VITE_SUPABASE_URL` | URL do projeto Supabase |
| `VITE_SUPABASE_ANON_KEY` | chave anon/public do Supabase |
| `LOVABLE_API_KEY` | opcional; somente se for usar a análise de câmera do navegador |

4. Faça o deploy. O Netlify vai mostrar o endereço do painel, por exemplo `https://nome-do-site.netlify.app`.
5. Volte às variáveis do Render e atualize `ALLOWED_ORIGINS` com a URL real do Netlify, sem barra final. Faça novo deploy do Render.
6. Faça novo deploy do Netlify depois de configurar `VITE_API_URL`; essa variável é aplicada durante o build.

## 4. Configure o firmware

1. Copie `include/secrets.example.h` para `include/secrets.h` no computador onde compila o firmware. Esse arquivo local é ignorado pelo Git.
2. Preencha `SOS_WIFI_SSID`, `SOS_WIFI_PASSWORD`, `SOS_API_URL` e `SOS_CAMERA_TOKEN`. Use o mesmo token do Render e a URL:

```text
https://<URL-REAL-DO-RENDER>/api/camera/frame
```

3. Compile e grave na placa com o ambiente `esp32-s3` do PlatformIO. A configuração já seleciona o perfil ESP32-S3 N16R8.
4. No painel, abra `/central`. O indicador da câmera fica conectado depois de receber quadros recentes.

O firmware valida TLS com o bundle CA confiável do Arduino-ESP32 e sincroniza o relógio via NTP. Mantém uma conexão WebSocket WSS e envia JPEGs binários sem esperar uma resposta HTTP por quadro; se a conexão cair, reconecta e usa o POST como contingência. O envio é serializado e tenta iniciar quadros com intervalo mínimo de 100 ms (limite teórico de 10 quadros/s), sem acumular quadros antigos. A câmera usa VGA e JPEG qualidade 12 para preservar detalhes úteis ao reconhecimento sem aumentar excessivamente cada imagem. Após validar autenticação, tamanho e JPEG, a API publica o quadro bruto e coloca a análise numa fila latest-only; um único worker do MediaPipe descarta pendências antigas. A inferência usa `model_complexity=0` em meia resolução. A persistência do alerta e as notificações ocorrem fora do worker de frames. O painel continua recebendo MJPEG em `/api/camera/stream` e consulta o status a cada segundo. Alertas mantêm confirmação de 1,5 s e cooldown de 10 s. A taxa real depende da captura, Wi-Fi, banda de upload e CPU do Render; o plano Free não garante latência rígida e o sistema não é vídeo fluido de 30 fps. O preview HTTP local da câmera continua disponível para desenvolvimento.

O WebSocket é apenas o transporte ESP32 → backend. A entrega backend → painel continua sendo MJPEG (`multipart/x-mixed-replace`) exibido pelo navegador em `<img>`, sem exigir mudança de URL ou configuração no Netlify.

Publique no Render uma versão que contenha `/api/camera/ws` antes de gravar o firmware atualizado. Se o monitor serial indicar que a rota WebSocket foi rejeitada com HTTP 403/404, o firmware mantém o envio POST e deixa de tentar WebSocket até reiniciar; após corrigir/publicar o backend, reinicie a placa para testar novamente.

## Endpoints da API Render

| Método | Caminho | Uso |
|---|---|---|
| `GET` | `/api/health` | saúde do backend |
| `POST` | `/api/camera/frame` | valida e enfileira o JPEG para análise em background; exige `Authorization: Bearer <CAMERA_TOKEN>` e `Content-Type: image/jpeg` |
| `WebSocket` | `/api/camera/ws` | recebe quadros JPEG binários autenticados com `Authorization: Bearer <CAMERA_TOKEN>`; usado pelo firmware, com POST como fallback |
| `GET` | `/api/camera/status` | conexão, horário do último quadro e candidato de gesto com horário de recepção do quadro analisado |
| `GET` | `/api/camera/stream` | stream MJPEG público com quadro e anotações do reconhecimento |
| `GET` | `/api/alertas` | lista alertas persistidos |
| `POST` | `/api/alertas` | cria alerta |
| `PATCH` | `/api/alertas/{id}` | atualiza status |
| `DELETE` | `/api/alertas/{id}` | apaga alerta |

## Antes de entregar os endereços

Faça estes testes depois de publicar:

1. Abra `https://<URL-REAL-DO-RENDER>/api/health`; deve retornar `{"status":"ok",...}`.
2. Abra `https://<URL-REAL-DO-RENDER>/api/camera/status`; antes de ligar a câmera, `connected` deve ser `false`.
3. Acesse `https://<URL-DO-NETLIFY>/central`; confira se o painel e a conexão do servidor aparecem.
4. Ligue a ESP32; após o primeiro quadro, o status deve mostrar a câmera conectada.
5. Teste os gestos: dois dedos = `PERDIDO`; mão fechada = `ACIDENTE`; mão aberta = `SEQUESTRO`. A confirmação é 1,5 s e o cooldown é 10 s.
6. Confirme que o alerta e o snapshot aparecem no painel e continuam no Supabase após reiniciar o serviço.

**Nota sobre localização:** o hardware atual não tem GPS. Até adicionar GPS à câmera, os alertas terão localização desconhecida; não use a localização do Render como se fosse a da câmera.
