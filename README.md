# 数论

《数论》是一套三卷本中文数学教材，涵盖代数数论、解析数论与丢番图几何。各卷均附习题解答、参考文献和索引，书稿仍在修订中。

| 卷次 | 书名 | TeX 入口 | 最新 PDF | 编 | 章 | 正文节 | 附录 |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: |
| 第一卷 | 代数数论与局部—整体方法 | [Book1.tex](Book1/Book1.tex) | [Book1.pdf](Book1.pdf) | 6 | 26 | 129 | A–C |
| 第二卷 | 解析数论与自守形式 | [Book2.tex](Book2/Book2.tex) | [Book2.pdf](Book2.pdf) | 7 | 34 | 155 | A–D |
| 第三卷 | 丢番图几何与现代算术 | [Book3.tex](Book3/Book3.tex) | [Book3.pdf](Book3.pdf) | 8 | 36 | 167 | A–E |

## 目录

```text
Book1.pdf、Book2.pdf、Book3.pdf      各卷最近一次成功构建的成品
BookN/
  BookN.tex                         单卷主文件
  FrontMatter/                      封面、序言和目录
  PartPP/PartPP.tex                 编题与编导读
  PartPP/ChapterCC/ChapterCC.tex     章首、各节入口、章末小结与习题
  PartPP/ChapterCC/SectionCCSS.tex   本节和节下主题条目
  Appendices/AppendixX/              附录章源码
  BackMatter/                       后记、参考文献及三类索引
  Figures/、Tables/                 图表源文件
Shared/                             共享排版、语义宏、书目库与索引样式
scripts/Build-Book.ps1              共享构建脚本
tmp/build/BookN/                    分卷构建目录，平时保留引用、目录、书目和索引缓存
```

各卷按章连续编号，附录从 A 开始。章号或节号旁的星号表示选读。

## 编译

在项目根目录运行以下命令。TeX Live 的 `xelatex` 须在 `PATH` 中，含引文的卷需要 `biber`，含索引条目的卷需要 `makeindex`。

```powershell
# 编译第一卷
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1 -Book 1

# 编译三卷
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

构建脚本从各卷目录和 `Shared/` 读取源码、书目与索引样式，可从空的 `tmp/build/BookN/` 开始编译。校验通过后，脚本更新根目录的 PDF，并在卷主文件旁更新同版 PDF 和 SyncTeX，供 TeXstudio 预览和源码跳转。

成功发布后，脚本清除临时 PDF、SyncTeX、逐轮日志和已经用完的控制文件。交叉引用、目录、排好的书目和索引留给下次首轮排版使用。构建失败时保留排错现场；成功但仍有排版或书目警告时，终端会指出保留的日志。需要追查某卷的实际输入或详细日志时，可运行 `./build.ps1 -Book 2 -KeepDiagnostics`，核查结束后清理该卷的诊断文件。

含引文的卷若在受限环境中遇到 Biber 启动错误 623（无效的系统 DLL 重定位），请在普通 Windows 终端运行同一构建命令。空书目卷会跳过 Biber。

本项目的共享样式依据本地《几何学》项目适配，编译所需样式随本项目保存。
