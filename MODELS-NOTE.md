# ZoneSight — after downloading the built app (1 page)

1. On GitHub: open the **Actions** tab → the latest **Build ZoneSight Windows** run →
   download the **zonesight-windows-release** artifact and unzip it.
   Inside you will find `zonesight_ai.exe` and an `ai-engine` folder.
   The engine program is already inside `ai-engine` — only the models are missing.

2. Put these **3 model files** into the `ai-engine\models\` folder
   (they are in the ZoneSight delivery on Google Drive — the text model is one file;
   the two vision files are joined from their parts, as explained in the delivery note):

   | File | Size |
   |---|---|
   | `zonesight-lora.gguf` | 531,067,872 bytes (~507 MB) |
   | `qwen2.5-vl-3b-q4_k_m.gguf` | 1,929,902,912 bytes (~1.80 GB) |
   | `qwen2.5-vl-3b-mmproj-fp16.gguf` | 1,338,428,544 bytes (~1.25 GB) |

3. Double-click `zonesight_ai.exe`. Done — the AI runs on your own PC,
   and live prices come from Binance's public feed (no account or key needed).

Keep the `ai-engine` folder next to the `.exe` — do not move one without the other.
