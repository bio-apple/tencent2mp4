# tencent_video2mp4

## 1.腾讯视频下载后的文件路径（Mac电脑）缓存目录:
```
        ~/Library/Containers/com.tencent.tenvideo/Data/Library/Application Support/Download/videoNew
```
## 2.缓存长什么样

```
<ID>.hls/
├── <ID>.m3u8          在线地址（token 会过期，别用）
├── offline.m3u8       本地索引（可能没有）
├── offline.gen.m3u8   脚本补的索引（自动生成）
├── tpt/               缩略图等
└── <ID>.hls_0_29/ ... 分片目录，里面是 0.ts、1.ts……
```

## 转换成mp4
```bash
./convert-all.sh                                    # 全部缓存一次转完，失败不中断
./convert-tenvideo.sh "<xxx.hls 目录>" [输出目录]     # 只转一个
./build-offline-m3u8.sh "<xxx.hls 目录>"             # 补索引（convert-tenvideo 会自动调）
```

输出落在脚本同目录，文件名为缓存 ID。看进度：`tail -f convert-all.log | tr '\r' '\n' | tail -3`。

## 手动转码（脚本不好使时）

**TS 类**

```bash
ID="<缓存ID>"
D="$HOME/Library/Containers/com.tencent.tenvideo/Data/Library/Application Support/Download/videoNew/$ID.hls"
OUT="$HOME/WorkBuddy AI/2026-12-29-11-56-45/$ID.mp4"

ffmpeg -hide_banner -v error -stats \
  -protocol_whitelist file,tcp,http,https \
  -i "$D/offline.m3u8" \
  -map 0:v:0 -map 0:a:0? \
  -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p \
  -c:a aac -b:a 128k \
  -movflags +faststart -max_muxing_queue_size 4096 \
  -y "$OUT"
```

**fMP4 类**

```bash
TMP="/tmp/$ID.joined.mp4"
find "$D" -name '*.ts' -print0 | xargs -0 ls \
  | awk -F/ '{print $NF"\t"$0}' | sort -n -k1 | cut -f2- \
  | while IFS= read -r f; do cat "$f" >> "$TMP"; done

ffmpeg -hide_banner -v error -stats -i "$TMP" \
  -map 0:v:0 -map 0:a:0? \
  -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p \
  -c:a aac -b:a 128k -movflags +faststart -max_muxing_queue_size 4096 \
  -y "$OUT"
rm -f "$TMP"
```

**参数速查**

| 参数 | 作用 |
|---|---|
| `-protocol_whitelist file,tcp,http,https` | 路径含空格，必须放开 file 协议 |
| `-map 0:v:0 -map 0:a:0?` | 取第一路视频/音频，`?` 表示无音轨也不报错 |
| `-preset veryfast -crf 20` | 速度画质平衡；`crf 23` 更小，`crf 18` 更清 |
| `-pix_fmt yuv420p` | QuickTime / 手机 / 电视全兼容 |
| `-movflags +faststart` | `moov` 提到文件头，支持边下边播 |
| `-max_muxing_queue_size 4096` | 3 小时长片防复用器队列溢出 |

源是 H.264/HEVC 时把 `-c:v libx264 ...` 换成 `-c copy`，秒级完成。

**耗时**：10 核机器约 **时长 ÷ 10 ≈ 分钟数**。产物是缓存的 3~4 倍属正常（VVC 10bit 压缩率高，H.264 8bit 同画质更大）。

## 脚本

| 脚本 | 用途 |
|---|---|
| `convert-tenvideo.sh <缓存目录> [输出目录]` | 单目录：自动判 TS/fMP4、自动补索引、h264/hevc 自动 copy、VVC 转码 |
| `convert-all.sh [输出目录]` | 遍历 `videoNew/*.hls` 逐个调用，统计成功/失败，不中断 |
| `build-offline-m3u8.sh <缓存目录>` | 生成 `offline.gen.m3u8`，已有则跳过 |

均为纯 ASCII，macOS 自带 bash 3.2 可跑。
