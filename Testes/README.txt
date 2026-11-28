INSTRUÇÕES PARA DOWNLOAD DE PLAYER
===================================

Este script gera instruções para download manual quando a automação não é possível.

Para baixar um vídeo do animesdigital.org:

1. Abra o navegador (Chrome, Firefox, Edge)
2. Acesse a página do episódio desejado
3. Pressione F12 para abrir o Console/DevTools
4. Vá em aba Network ou Ferramentas de Desenvolvedor
5. Atualize a página do episódio
6. Filtre por m3u8 ou mp4 na busca
7. Clique no arquivo de vídeo retornado
8. Botão direito -> Copy address
9. Cole a URL e pressione Enter
10. Retorne para este script para confirmar o download

EXEMPLO DE COMANDO CURL + FFmpeg:

curl -k -X POST 'https://api.anivideo.net/cdn/execute' ^
  -H 'User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36' ^
  -H 'Content-Type: application/x-www-form-urlencoded' ^
  -d 'token=SEU_TOKEN_AQUI&a=b&c=...&u=URL_VIDEO_URL' ^
  -o temp-video.ts
ffmpeg -i temp-video.ts -c copy arquivo_final.mp4

ARIA2C HLS DIRECTO:
  aria2c -x 5 -s 6 -k 1M 'https://seu-link-m3u8-aqui.m3u8' -o arquivo.mp4
