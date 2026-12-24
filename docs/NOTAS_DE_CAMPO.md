# jidar — notas de campo

[English](FIELD_NOTES.md)

Problemas reais encontrados em duas instalações (Raspberry Pi 4, Raspberry Pi OS, Python 3.11+, ReSpeaker 2886:0018) e o que resolveu cada um. Itens com ✔ já são aplicados pelo `station/install.sh`.

## Driver e permissões
1. ✔ `AttributeError: 'array.array' has no attribute 'tostring'` (Python 3.11+): em `tuning.py`, trocar `.tostring()` por `.tobytes()`.
2. ✔ `USBError Errno 13 Access denied`: regra udev `99-respeaker.rules` com `MODE="0666"` para `2886:0018`; recarregar e reconectar o cabo. Rodar **sem** `sudo` (o pyusb não é visível sob sudo).
3. ✔ `pip install pyusb websockets --break-system-packages`.
4. ✔ Rodar os scripts dentro da pasta `usb_4_mic_array` (senão `ModuleNotFoundError: tuning`).

## Portas
5. A porta 8080 costuma ser de outro serviço (gotty do BirdNET-Pi): o painel usa **8181**; WebSocket em 8765. Se "port in use": `pkill -f dashboard_server.py`.

## Banco do detector
6. ✔ "Database is busy / locked": `PRAGMA journal_mode=WAL;` no `birds.db` e leitura com `?mode=ro` e `timeout=10`.
7. ✔ BirdSuite: a tabela `detections` **não tem `Com_Name`**. O `correlate.py` seleciona só `Date, Time, Sci_Name, Confidence, File_Name` e usa o nome científico como alternativa ao nome em português.
8. ✔ O leitor de rótulos aceita dicionário `{científico: nome}` e lista de strings `Cientifico_Nome`.

## Correlação
9. ✔ O detector de voz (`is_voice`) do ReSpeaker nunca disparou nos Pis testados. Com `min_voice_fraction` > 0 tudo cai em `baixa_atividade`: usar `0.0`.
10. ✔ `rotation_offset` é aplicado **uma vez**, no `correlate.py`; o `doa_log.csv` fica bruto.
11. ✔ **Desempenho**: a primeira versão varria o log inteiro a cada detecção (10 mil detecções × 86 mil leituras ≈ 1 min, com execuções do cron empilhando). Com busca binária (`bisect`): ~1 s no Pi.
12. ✔ `doa_logger` lê a cada 1 s e dá `flush` a cada 5 linhas.

## Calibração do Norte
Veja o passo a passo no README. Observações de campo:
- Com o microfone **dentro de casa**, a calibração saiu limpa (180,0–180,5°), mas uma segunda fonte no mesmo cômodo leu ~307° em vez de ~233°: reflexão em parede. Calibre ao ar livre sempre que possível.
- O offset vale só para a posição e orientação atuais do microfone.

## Segurança
13. ✔ O servidor da porta 8181 serve **só `web/`** (onde está o `dashboard.html`). Antes servia a pasta inteira, expondo o `config.json` (com o token) na rede local.
14. ✔ `config.json` com `chmod 600`; o instalador não o sobrescreve.
15. Repositório público: **nunca** versione o `config.json` real. O `.gitignore` já o exclui; versione só o `config.example.json`.
16. Token fine-grained: só o seu repositório, *Contents: Read and write* + *Metadata: Read-only*. Cole direto no `nano`. Se aparecer em chat, log ou `cat`, revogue e gere outro.

## Hardware e estabilidade
17. Pi 4 sem cooler chegou a 82 °C, com throttling e queda de rede. Com cooler ativo: 37–47 °C (56 °C sob análise). Confira com `vcgencmd measure_temp` e `vcgencmd get_throttled` (`0x0` = sem subtensão).
18. **Queda do ReSpeaker no USB**: `dmesg` mostrou desconexões repetidas e o detector perdeu o dispositivo (`Cannot get card index for ArrayUAC10`). Causa provável: mau contato no cabo. Diagnóstico: `sudo dmesg -T | grep -iE "usb.*(disconnect|new full-speed)"`. Reinicie gravação e análise pela interface do detector.
19. Em instalação externa com extensão USB, use extensão **ativa** de boa qualidade: USB instável derruba a gravação inteira.

## Rede
20. Alguns roteadores (ex.: o padrão da Starlink) não reservam IP. Fixe o IP no próprio Pi. Exemplo (Wi-Fi, NetworkManager; ajuste nome do perfil, endereço e gateway):
    ```bash
    nmcli con show                                   # descubra o nome do perfil
    sudo nmcli con mod "<perfil-wifi>" ipv4.method manual \
      ipv4.addresses 192.168.1.50/24 ipv4.gateway 192.168.1.1 ipv4.dns "192.168.1.1 1.1.1.1"
    sudo nmcli con up "<perfil-wifi>"
    ```
    Arme um desfazer automático antes (`systemd-run --on-active=180 ...` voltando para `auto`): um erro aqui derruba o SSH. O nome `<hostname>.local` (mDNS) serve de plano B.

## Detector (BirdSuite)
21. Aviso amarelo "a estação parece estar em…": clique **Não mudou**. "Atualizar esta localidade" troca as coordenadas gravadas nas detecções.
22. Não atualize o detector durante calibração ou testes: a atualização reinicia serviços e pode mudar o esquema do banco que o `correlate.py` lê.
23. ✔ Se existirem serviços `japidar-*` (nome antigo), o instalador recusa continuar, pois disputariam as portas. Remova com `systemctl disable --now` e apague a unit.

## Publicação
24. Fluxo: `correlate` (cron 5 min) → `detections_com_azimute.csv` → `export_json` (cron 15 min) → `data.json` via API do GitHub → GitHub Pages (`index.html`).
25. Nas primeiras horas, o CSV só tem azimute das detecções **posteriores** ao início do `doa_logger` (`sem_dados` antes). O mapa enche com o tempo.
26. O deploy do Pages já falhou uma vez por timeout do lado do GitHub. Veja a aba *Actions* e refaça o push.
27. O `doa_log.csv` cresce ~5 MB/dia. Se o disco apertar, mantenha só as últimas 48 h.

## Verificação pós-instalação
```bash
systemctl is-active jidar-doa jidar-server jidar-web                  # 3x active
crontab -l | grep -c jidar                                            # 2 (1 sem token)
tail -3 ~/usb_4_mic_array/doa_log.csv                                 # leituras novas por segundo
cd ~/usb_4_mic_array && time python3 correlate.py                     # ~1 s, "N ok"
sudo dmesg -T | grep -iE "usb.*(disconnect|new full-speed)" | tail -3 # sem repetições
```
