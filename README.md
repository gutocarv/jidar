# jidar

**🇧🇷 Português** · [🇬🇧 English](README.en.md) · [🇪🇸 Español](README.es.md)

**Mapa de territórios acústicos de aves, em tempo real.**
Um detector de espécies (BirdNET) diz *quem* canta; um microfone de 4 canais (ReSpeaker) diz *de onde*. O jidar cruza as duas coisas e desenha cada canto num mapa polar em volta da casa, orientado ao Norte.

🗺️ **Mapa ao vivo (estação Serra do Japi, SP):** https://gutocarv.github.io/jidar/

<!-- opcional: coloque aqui uma captura de tela do mapa, ex.: docs/mapa.png -->

---

## O que ele faz

- Registra a direção de chegada do som (DOA) 1 vez por segundo.
- Cruza cada detecção de espécie com a direção medida no mesmo instante (janela de ±3 s).
- Mostra num painel local (rede da casa, tempo real) e publica um mapa público atualizado a cada 15 min, sem servidor: o Pi grava um `data.json` no GitHub e o GitHub Pages serve a página.

**O mapa público** (`index.html`, um único arquivo, sem build):

- filtro de espécies **aditivo** (busca, "mais ativas", grupos taxonômicos);
- **janela de tempo** arrastável numa linha do tempo, por período ou "mesmo horário, todos os dias";
- zoom e pan (roda, arrastar, pinça no celular), barra de escala;
- cores por grupo taxonômico; painel lateral com foto (Wikipedia).

## Como funciona

```
detector (BirdSuite / BirdNET-Pi) → birds.db ──┐
ReSpeaker → doa_logger.py → doa_log.csv ───────┤
                                               ▼
                       correlate.py (cron 5 min) → detections_com_azimute.csv
                                               │
              ┌────────────────────────────────┴───────────────┐
              ▼                                                ▼
 dashboard_server.py (WebSocket) → dashboard.html      export_json.py (cron 15 min)
        painel local, tempo real                        → data.json no GitHub → Pages → index.html
```

O `rotation_offset` (calibração do Norte) é aplicado **uma única vez**, no `correlate.py`; o log bruto do microfone nunca é alterado.

## Requisitos

- Raspberry Pi 4 ou 5 (**cooler ativo**: sem ele chegou a 82 °C e perdeu a rede), Raspberry Pi OS com Python 3.11+.
- Um detector que grave num `birds.db` SQLite: BirdSuite ou BirdNET-Pi.
- [ReSpeaker USB 4-Mic Array](https://wiki.seeedstudio.com/ReSpeaker-USB-Mic-Array/) (USB `2886:0018`).
- Uma conta no GitHub (para o mapa público; opcional).

## Instalação (Pi)

```bash
git clone https://github.com/SEU_USUARIO/jidar.git
cd jidar/station
bash install.sh          # como usuário normal, SEM sudo na frente
```

Sem git no Pi: `bash tools/make-kit.sh` no seu computador gera `jidar-kit.tar.gz`; copie com `scp`, `tar xzf` e rode `install.sh` dentro da pasta.

O instalador é idempotente: instala dependências, o driver do ReSpeaker (com o ajuste para Python 3.11+), a regra udev, o modo WAL do banco, três serviços systemd (`jidar-doa`, `jidar-server`, `jidar-web`) e dois crons. Nunca sobrescreve um `config.json` existente.

Se o seu banco não estiver em `~/BirdSuite/config/data/birds.db`, rode com `BIRDNET_DB=/caminho/birds.db bash install.sh` e ajuste `db_path` no `config.json`.

### 1. Calibrar o Norte

O ReSpeaker não sabe onde é o Norte; você diz a ele uma vez.

1. Ponha uma caixa de som tocando um canto conhecido **ao Sul** do microfone, em linha reta, volume alto, sem outras fontes fortes.
2. Rode `python3 correlate.py` e leia o azimute atribuído àquelas detecções:
   `awk -F, '$1 ~ /HH:MM/ && $4 == "NOME" {print $1, $6}' detections_com_azimute.csv`
3. `rotation_offset = 180 − azimute_lido`. Coloque em `config.json` e rode `correlate.py` de novo: deve sair ~180°.
4. Confira ao Leste (deve sair ~90°). Se mexer ou girar o microfone, refaça.

### 2. Publicar o mapa (opcional)

1. Faça um *fork* deste repositório e ative **Settings → Pages → Deploy from branch → main / (root)**.
2. Crie um token *fine-grained*: só o seu repositório, **Contents: Read and write** + Metadata: Read-only.
3. No Pi: `nano ~/usb_4_mic_array/config.json` e preencha `github.token` e `github.repo` (`seu_usuario/jidar`). **Cole o token só aí**: nunca em chat, e-mail ou commit.
4. Rode `bash install.sh` de novo: ele agenda a exportação (`export_json.py`, a cada 15 min).
5. Em ~2 min o mapa aparece em `https://SEU_USUARIO.github.io/jidar/`.

> ⚠️ **Privacidade.** O `data.json` publicado contém espécies, horários e direções, e as dimensões da casa; **não** contém coordenadas. Mesmo assim, o conjunto de detecções revela rotinas e o lugar onde a estação está. Decida se isso pode ser público.

## Estrutura do repositório

| Caminho | Conteúdo |
|---|---|
| `index.html` | Mapa público (página única, lê `data.json`). |
| `data.json` | Gerado pela estação. **Não edite.** |
| `station/` | Tudo que roda no Pi: `install.sh`, `doa_logger.py`, `correlate.py`, `dashboard_server.py`, `dashboard.html`, `export_json.py`, `config.example.json`. |
| `docs/` | Notas de campo (problemas reais e soluções), PT e EN. |
| `tools/make-kit.sh` | Empacota `station/` em `jidar-kit.tar.gz`. |

## Formato do `data.json`

```json
{
  "station": "nome", "house": {"width_m": 12, "height_m": 9, "axis": "NS"},
  "exported_at": "2026-12-24T07:30:02", "hours": 48, "total": 10849, "ok": 7827,
  "detections": [{
    "datetime": "2026-12-24 07:12:41", "sci_name": "Pitangus sulphuratus",
    "name_pt": "Bem-te-vi", "confidence": 0.91,
    "azimute": 180.2, "azimute_std": 1.4, "quadrante": "S", "qualidade": "ok"
  }]
}
```

`qualidade`: `ok`, `azimute_disperso`, `baixa_atividade` ou `sem_dados`. O mapa desenha só `ok`.

`house`: por herança de nomes, `width_m` é a dimensão no eixo **Norte–Sul** e `height_m` no eixo **Leste–Oeste** (hoje 12 e 9).

## Limitações conhecidas

- Direção, não posição: um ponto é "veio dessa direção", não "estava a X metros". A distância exige duas ou mais estações.
- Reflexões em paredes enviesam o azimute dentro de casa; o ideal é o microfone ao ar livre.
- O offset vale só para a posição e orientação em que foi calibrado.

Mais detalhes e o histórico de problemas em [`docs/NOTAS_DE_CAMPO.md`](docs/NOTAS_DE_CAMPO.md).

## Roteiro

Microfone externo (extensão USB ativa de 4 m, caixa IP67) · segundo ReSpeaker para altitude · várias estações num mesmo mapa · mapa de calor angular.

## Créditos

[BirdNET](https://birdnet.cornell.edu/) (Cornell Lab of Ornithology / TU Chemnitz) · BirdNET-Pi · BirdSuite · [Seeed/ReSpeaker `usb_4_mic_array`](https://github.com/respeaker/usb_4_mic_array) (driver DOA) · miniaturas da Wikipedia.

## Licença

MIT. Veja [`LICENSE`](LICENSE). Projeto de **Guto Carvalho**, Serra do Japi, SP.
