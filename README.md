# SOS Vision — nuvem

Projeto de detecção de gestos com processamento remoto:

- `backend/`: API FastAPI, OpenCV e MediaPipe publicada no Render.
- `alert-buddy-tech-main/`: painel React publicado no Netlify.
- `src/`: firmware PlatformIO para ESP32-S3 N16R8 + OV5640.
- `include/secrets.example.h`: modelo de configuração local do firmware.

Guia completo de publicação, variáveis de ambiente e configuração do Supabase:
[DEPLOY_PARA_ENVIAR.md](DEPLOY_PARA_ENVIAR.md).

## Testar localmente sem deploy

Com Python, as dependências do projeto, Node.js e `npm install` já configurados em `alert-buddy-tech-main`, inicie o ambiente local:

```powershell
powershell -ExecutionPolicy Bypass -File .\dev-local.ps1
```

O script abre o FastAPI e o painel em janelas separadas. Acesse `http://localhost:5173/central`; a API e a documentação ficam em `http://localhost:8001` e `http://localhost:8001/docs`. O backend usa SQLite em `backend/local_alertas.sqlite3`, não requer credenciais do Supabase e mantém os alertas locais entre reinicializações. `MODO_TESTE` desativa notificações externas.

Para testar a OV5640 diretamente contra o backend local, conecte o computador e a ESP32 à mesma rede Wi-Fi. No `include/secrets.h` já existente, configure a URL `http://<IPv4-do-computador>:8001/api/camera/frame` usando o endereço mostrado por `ipconfig`, e o token local impresso pelo script. Se o Windows Firewall perguntar, permita a porta 8001 na rede privada. Compile com `pio run -e esp32-s3-local` e grave com `pio run -e esp32-s3-local -t upload`. Esse perfil habilita HTTP somente para desenvolvimento; o perfil normal `esp32-s3` continua exigindo HTTPS. Ao terminar, restaure a URL HTTPS do Render e o token real antes de compilar para produção. Para parar os serviços, pressione Ctrl+C nas janelas do backend e do frontend.

As alterações feitas enquanto o painel aponta para `localhost` não são publicadas. Para firmware, use `pio run -e esp32-s3`; grave a placa somente quando quiser testar na câmera física.

Nunca publique `include/secrets.h`, arquivos `.env` ou chaves privadas.
