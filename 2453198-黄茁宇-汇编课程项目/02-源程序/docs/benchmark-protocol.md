# ScanLite 课堂照片测试

2026 年 12 月 17 日，在 Apple M5、macOS 27.2.1 上原生运行。Apple Clang 21.0.0，CMake Release，`-O3 -DNDEBUG -std=c++17 -arch arm64 -mmacosx-version-min=14.0`。扫描内核按单线程执行。没有把 OCR、文件读写和图像编解码计入汇编性能。

本轮使用 14 张手机实拍 JPEG。01、02、07、08 为课堂投影，03–05 为试卷，06 为实验册，09 为带手写解答的积分练习，10–13 为手写实验报告，14 为数字方格表。10 和 11 拍的是同一页。原图宽 2673–4096 像素，高 1610–4096 像素。测试前在原图上固定了文字选区、人工抄录和计时用的四角，见 [regions.json](../benchmarks/classroom/regions.json)。

## 扫描与文字识别

每张图先单独尝试自动定位，再按原始画幅运行两种后端。自动定位没有在这批图上返回四角，不能从这次测试推算自动校正误差。两种后端采用相同的背景窗口 101、局部窗口 31、k = 0.2、R = 128。逐项核对五张整图 PGM，70 组 SHA-256 相同。输入与两种后端的散列、识别原文保存在 [results.json](../benchmarks/archive/classroom/results.json)。

在每张整图的相同位置截取无损 PNG 交给 Apple Vision，版本为 VNRecognizeTextRequest revision 3，识别语言 zh-Hans，精确模式，关闭语言纠错和自动语言识别。保留识别顺序，取首选文本。对识别结果和人工抄录做 Unicode NFKC 规范化，删除空白，保留标点。逐个选区计算 Levenshtein 距离，求和后除以参考字符总数。识别为空时按全部漏读计。

| 输入 | 14 个选区，199 字符 | 去掉重拍 11，190 字符 |
| --- | ---: | ---: |
| 原灰度 | 19 / 9.55% | 17 / 8.95% |
| 增强灰度 | 14 / 7.04% | 12 / 6.32% |
| 全局 Otsu | 37 / 18.59% | 34 / 17.89% |
| 局部 Sauvola | 18 / 9.05% | 15 / 7.89% |
| 增强后黑白 | 24 / 12.06% | 22 / 11.58% |

第 08 张投影在原灰度下漏掉全部六个字，增强后全部读对。第 14 张的数字表头在原灰度下漏了一个数字，增强灰度有三处错误。四张手写报告共 35 个参考字符，原灰度与增强灰度分别有 10 和 9 处错误。这些短选区无法覆盖整页内容，也没有逐像素的人工标注，故没有计算笔画召回率或背景误判率。

## 四张照片的分段计时

使用手动四角，分别选取投影画面、实验册正文、手写报告和上方完整的方格表。每张照片启动一个进程。预先计算 C++ 参考输出，四种配置各预热 10 轮，正式测量 50 轮，轮换先后顺序并定期反向。每次记录从透视采样到增强后二值化完成的时间，计时结束后核对灰度、增强和黑白三张图的像素。固定选区不执行检测，CSV 中 detect_ns 为 0。

| 编号 | 校正后尺寸 | C++ | 加列更新 | 再加阈值 | 再加透视 | 加速比 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| [01](../benchmarks/archive/classroom/timing/01.csv) | 3142 × 1684 | 42.0815 | 41.9713 | 36.7694 | 29.9280 | 1.406 |
| [06](../benchmarks/archive/classroom/timing/06.csv) | 2912 × 3351 | 78.3806 | 78.1990 | 68.5029 | 56.3537 | 1.391 |
| [12](../benchmarks/archive/classroom/timing/12.csv) | 2475 × 2873 | 66.7253 | 66.5418 | 59.6055 | 50.5541 | 1.320 |
| [14](../benchmarks/archive/classroom/timing/14.csv) | 2426 × 2090 | 40.5281 | 40.4387 | 35.4121 | 28.8993 | 1.402 |

时间为各组 total_ns 的中位数，单位毫秒。加速比用首列时间除以最后一列时间。汇总脚本另报从小到大第 48 个观测值作为 P95。总时间包括透视采样与灰度化、光照补偿和 Sauvola 二值化，省略自动定位、校验、OCR 和读写。未校正的图不会经过第三个汇编函数。每张图只做了一次独立进程测量，列更新单独造成的微小差别不宜解读为稳定收益。

## 复算和重跑

在源程序根目录运行以下命令，仅读取现有记录，无需提供照片。

```sh
python3 benchmarks/classroom/metrics.py
python3 scripts/summarize-kernels.py
```

提交包只附第 06 张实验册的演示副本，去除了 EXIF 等拍摄元数据和附加图像。主图 JPEG 压缩数据未重编码。系统解码器处理副本与原件有细微差异，本机测得灰度最大相差 5 级，副本用于演示流程。要核对原始文件散列或重跑全部实验，需要本地保存的原始 JPEG。按编号把它们放入独立的 photos 目录并命名为 01.jpg 至 14.jpg。按 README 构建后，在支持 Vision 的 macOS 终端运行，另需 Swift 和带 Pillow 的 Python 3。

```sh
swiftc -parse-as-library -O benchmarks/classroom/recognize.swift -o build/quality-ocr
python3 benchmarks/classroom/evaluate.py build/scanlite build/quality-ocr build/check photos/??.jpg
python3 benchmarks/classroom/metrics.py build/check/results.json
python3 benchmarks/classroom/report.py build/check build/check.html
python3 benchmarks/classroom/time_photos.py build/scanlite_bench build/timing photos/01.jpg photos/06.jpg photos/12.jpg photos/14.jpg
python3 scripts/summarize-kernels.py build/timing/*.csv
```

使用新的输出目录。先检查解码后的灰度图，特别是带附加图像的 JPEG。受限环境中若出现整页纯白或 Vision 失败，应废弃这批记录，恢复正常解码后重跑。图像对照页仅嵌入选区，完整照片及扫描 PDF 均留在本机。
