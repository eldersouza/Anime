INSTRUÇÕES PARA DOWNLOAD MANUAL DE VÍDEOS DO ANIMESDIGITAL.ORG
=====================================================================

O site animesdigital.org pode bloquear downloads diretos de arquivos .m3u8.
Neste caso, você precisará baixar manualmente.

PASSOS PARA DOWNLOAD MANUAL:
------------------------------

1. Abra o episódio no navegador:
   https://animesdigital.org/video/a/139024/

2. Pressione F12 e vá na aba "Network"

3. Atualize a página e procure por requisições .m3u8

4. Clique na requisição .m3u8 (frequência 1080p ou mais alta)

5. No painel lateral, clique em "Copy" -> "Copy address"

6. Use FFmpeg para baixar:
   ffmpeg -i "URL_DO_M3U8_COPIADO" -c copy "S01E01.mp4"

OPÇÕES ALTERNATIVAS:
--------------------

Se o script automaticamente falhar ao baixar com aria2c:

1. Instale FFmpeg manualmente se ainda não tiver
   https://ffmpeg.org/download.html

2. Use a opção -FFmpeg diretamente no script (disponível na próxima versão)

REFÊRENCIAS:
-------------
- Site: https://animesdigital.org/
- FFmpeg: https://ffmpeg.org/
- aria2c: https://aria2.github.io/ (suporta HLS/m3u8 nativamente)

TROUBLESHOOTING:
----------------

Q: O script não encontra episódios?
A: Verifique se a URL da página principal está correta.

Q: O script encontra episódios mas não extrai o m3u8?
A: O site pode estar mudando a estrutura HTML. Verifique se o regex ainda funciona.

Q: aria2c não funciona?
A: Use FFmpeg como alternativa. O script já tenta usar FFmpeg automaticamente.
