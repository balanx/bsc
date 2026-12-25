# 原生端口问题与验证报告

[语法与需求](syntax.md) · [编译器实现](impl.md) · [使用限制](syntax.md#10-使用限制) · [升级步骤](syntax.md#111-升级步骤) · [验证清单](#1-验证清单) · [当前回归](#11-当前回归) · [遗留问题](#2-遗留问题) · [运行环境](#附录a-运行环境)

## 1. 验证清单

[基本端口](#12-基本端口) · [组合接口](#13-组合接口) · [条件端口](#14-条件端口) · [独立生成](#15-独立生成) · [布局和性能](#152-方案-c-布局和性能) · [命名和增量检查](#153-命名和增量编译)

### 1.1 当前回归

2026-12-25 取消模块别名对时钟和复位形参的专门限制后，选取[模块别名和综合根](specialization/specialization.exp)、[跨包转出与时钟参数](native/native.exp)、[条件端口](conditional/conditional.exp)的相关用例，**158 项全部通过**。另用 [SpecAliasClocks](specialization/SpecAliasClocks.bsv) 单独验证二进制依赖。只提供目标包 `SpecRootClock.bo` 时，关闭版本和时间戳后，5 份 RTL 与从源码编译的结果逐字节一致。Verilator 检查通过，Icarus Verilog 和 Bluesim 仿真均得到 `y = 15`。

2026-12-25 统一[生成接口的转出](syntax.md#43-生成的接口类型)并限制包的 `import`、`export` 不得折行、每行最多一条后，仅运行相关回归。选取基本端口、模块头、模块别名、BSV 导入导出的相关用例，另跑 [gensign](../bsc.driver/gensign/gensign.exp)、[unused_imports](../bsc.driver/unused_imports/unused_imports.exp)、[EBadExport](../bsc.interra/messages/EBadExport/EBadExport.exp) 和 [makedepend](../bsc.bluetcl/packages/makedepend/makedepend.exp)。合计 **388 项通过，4 项预期失败，0 项意外失败**。以下全回归数字对应这两处修改之前的版本。

2026-12-25 加入输出寄存器重名检查（G0150）和同名异型端口的分支检查（P0227）后，在独立目录中启用 5 个长测试，与常规套件一起执行 `env -u LD_LIBRARY_PATH make -j12 INIT=bsc SYSTEMCTEST=0 DO_INTERNAL_CHECKS=1 checkparallel`。881 个 `.exp` 合计 **26,686 项通过，133 项预期失败，0 项意外失败**。逐项对照修改前的记录，只有 [基本端口](native/native.exp) 新增 15 项、[条件端口](conditional/conditional.exp) 新增 19 项。`bsc.autoifc` 原有的 258 个生成 RTL 文件逐字节不变。

<details>
<summary>修改前的回归记录和历次 RTL 对照</summary>

2026-12-25 在本仓库中用测试套件自带的并行目标运行：编译器、读回工具、Bluesim 运行库和标准库按官方默认方式构建（真正的 Yices 和 STP，见[附录 A.2](#a2-从新的仓库构建)），源码为 v0.3.0（本仓库的 `026084dc`）加上本节末尾所列的修改；在 `testsuite/` 下执行 `env -u LD_LIBRARY_PATH make -j12 INIT=bsc SYSTEMCTEST=0 DO_INTERNAL_CHECKS=1 checkparallel`，用时约 10 分钟。清空 `LD_LIBRARY_PATH` 是为了确认用的是本仓库构建的求解器。启用 Verilog、Bluesim 和中间文件读回，未启用 SystemC。新仓库默认不启用长测试，用 `make -C bsc.long_tests MPEG4 conflict_free_large log2_loop` 启用与以前相同的 5 个 `.exp` 后，在 `bsc.long_tests` 中同样用 `checkparallel` 补跑（56 项，全部通过），之后用 `make -C bsc.long_tests disable` 关闭。881 个 `.exp` 各自的 `testrun.sum` 合计 **26,652 项通过，133 项预期失败，0 项意外失败**，没有 unresolved 或 untested 项。重建编译器后的第一次运行中，bsc.lib 的 Divide、SquareRoot 有 4 个 Bluesim 用例（16 项）失败：编译器的版本号随提交变了，标准库中外部函数的 `.ba`（如 `rand32.ba`）记录的仍是旧版本号，Bluesim 链接时报 S0005；按 [A.1](#a1-linux) 重建标准库后，本次运行全部通过。v0.2.2 起几次重构的 RTL 对照：bsc.autoifc 生成的 238 个 RTL 文件与重构前保存在仓库外 `../bsc-rtl/`（相对仓库根目录）的基线比较，只改编译器时逐字节相同；v0.2.5、v0.2.8 改了 Prelude，各有 6 个文件中展开器生成的中间信号编号移动，按 [syntax.md §8.4](syntax.md#84-生成检查与增量编译) 归一后相同（v0.2.8 的 `native/mkRangeDynamic.v` 还须代入表达式名中嵌着的编号，见[可选改进](#21-可选改进记录确认需要时再做)）。v0.3.0 相对 v0.2.10 的修改：`output reg` 的写入信号改用端口名（`cnt$D_IN`、`cnt$EN`），bsc.autoifc 中 18 个 RTL 文件的变化只有改名和随之而来的语句顺序；原生模块的 `Clock`、`Reset` 参数以参数名为端口名（`c2`、`r2`），15 个 RTL 文件的变化只有改名、对齐和换行，以及两个文件中两个时钟域的 `always` 块对调；`no_default_clock` 去掉原生模块的 `CLK` 引脚，包括作 Bluesim 顶层，原有用例的 RTL 不变；`no_default_reset` 的模块中寄存器写初值时报 P0225。bsc.autoifc 因此从 1,075 项增至 1,132 项。本次回归还包含 v0.3.0 之后的修改：新增不写 `package` 的用例（[NativeNoPkg](native/NativeNoPkg.bsv)）和门面包转出原生模块的用例（[NativeFacadeUse](native/NativeFacadeUse.bsv)）；`import`、`export` 行尾的 `;` 可省（解析器改动，见 [syntax.md §4.3](syntax.md#43-生成的接口类型)，用例 [LineEndUse](header/LineEndUse.bsv)），上游 [makedepend](../bsc.bluetcl/packages/makedepend/makedepend.exp) 的一个期望随之更新。bsc.autoifc 增至 1,159 项。v0.1 的全回归比 `autoifc` v1.2 多出 85 项：40 项是 `<>` 连接基本端口的用例（[NativeBasicConnect](native/NativeBasicConnect.bsv)）；11 项是补充的用例（端口列表中的 `inout`、原生根作 Bluesim 顶层的两种链接、不单独综合的老语法模块内联）；34 项来自 v0.1 之前先放入的 4 个独立修复的测试：bsc.binary 的 [`deterministic`](../bsc.binary/deterministic/deterministic.exp)（10 项）、bsc.driver 中 [`depend`](../bsc.driver/depend/depend.exp) 的 `-u` 场景（15 项）和 bsc.verilog 的 [`bit_blast`](../bsc.verilog/bit_blast/bit_blast.exp)（9 项）；b1197 的期望更新在 `autoifc` 中已有。环境中没有 `showrules` 工具，[bsc.showrules](../bsc.showrules/) 整组跳过。

</details>

| 范围 | 通过 | 预期失败 | 意外失败 |
|---|---:|---:|---:|
| 30 个常规套件 | 26,630 | 133 | 0 |
| [长测试](../bsc.long_tests/) | 56 | 0 | 0 |

下列专项结果已计入常规套件。[bsc.autoifc](./) **1,193 项全部通过**，含 184 次 `.bo` 读回、11 次 `.ba` 读回和 6 次 Verilator 检查。

| 范围 | 通过项 |
|---|---:|
| `body / clocks / connect / header / interface / names / params` | 223 |
| [基本端口](native/native.exp) | 463 |
| [独立生成](specialization/specialization.exp)，含 E25、模块别名、多个综合根和 23 组文件检查 | 157 |
| [组合接口](composite/composite.exp) | 230 |
| [条件端口](conditional/conditional.exp) | 120 |

[bsc.bluetcl](../bsc.bluetcl/) 实际运行 **265 项，全部通过**，含 [43 项端口检查](../bsc.bluetcl/targeted/port_types/port_types.exp)和 [45 项老接口包装检查](../bsc.bluetcl/packages/expandPorts/expandPorts.exp)。默认安装未注册可选的 [InstSynth](../bsc.bluetcl/packages/InstSynth/InstSynth.exp) 包，该组另测，未计入总数。

[b1197](../bsc.bugs/bluespec_inc/b1197/b1197.exp) 对照 [`FixedPointLibrary` 的接口转储](../bsc.bugs/bluespec_inc/b1197/FixedPointLibrary.bo.dumpbi-out.expected)，检查实际导入包和 `Min#(ni, 1, 1)` 约束。另用 [`mult_errors`](../bsc.driver/mult_errors/mult_errors.exp) 复核导入诊断包时的 G0088 错误和警告。

**可选脚本的限制。** 在临时目录用 `TCLLIBPATH` 注册仓库的 [InstSynth.tcl](../../util/bluetcl-scripts/InstSynth.tcl) 后，单独运行 BSV 流程的 11 项检查全部通过，含两个生成的 `.include.bsv` 文件和 `sysInst` 综合。原测试连续运行两种语法，3 项通过、10 项失败。新旧 Bluetcl 的 `-bh` 都返回 `FIFO.mkFIFO`，脚本的 [`unQualType`](../../util/bluetcl-scripts/InstSynth.tcl) 只去掉 `::` 前缀，查找失败后留下不完整的 `FIFO.include.bsv`，影响后续检查。

从仓库根目录执行以下命令重建并复测，环境变量见[附录 A](#a1-linux)。结果写在各目录的 `testrun.sum` 中，最后一条命令合计全部计数。日志末尾 `Brief list of results` 列出每个 `.exp` 中 PASS、XFAIL 以外的行，没有失败时只有 `NOTE`。

```bash
make -C src/comp install install-utils   # 编译器、Bluetcl 和读回工具
make -C src/bluesim install               # Bluesim 运行库
make -C src/Libraries install             # 标准库
export PATH="$HOME/.local/dejagnu/bin:$PATH"
cd testsuite
make -j12 INIT=bsc SYSTEMCTEST=0 DO_INTERNAL_CHECKS=1 checkparallel   # 全部套件
make -C bsc.autoifc SYSTEMCTEST=0 DO_INTERNAL_CHECKS=1 check            # 只测 bsc.autoifc
find . -name testrun.sum | xargs grep -h '^# of' | \
    awk '{n[$3" "$4] += $NF} END {for (k in n) print k ": " n[k]}'
```

### 1.2 基本端口

#### 1.2.1 手写对照

E 系列用手写接口检查 BSV 的既有行为。E12、E13、E18c、E22 见[组合接口](#13-组合接口)，E25 见[独立生成](#15-独立生成)。

| 用例 | 检查点 |
|---|---|
| [E0、E2](connect/) | `E0Add` 提供常就绪、常使能的子模块。实例连线构成组合环报 G0032 |
| [E1、E5、E6](header/) | 子接口按 `si_ready`、`ci_0_ready` 命名。`mkTest u4;` 会被当成变量声明，`assign` 为保留字 |
| [E3](body/E3Clash.bsv)、[E3b](names/E3bClash.bsv) | 手写同名方法与局部变量冲突报 T0011，用户实例与端口同名报 G0027 |
| [E7、E14、E14b、E15、E16](body/) | 普通变量未赋值报 P0040，内层 `let` 遮蔽报 P0102，同域重复定义报 T0011。E15 手写循环计数检查，E16 的变量更新按最后一次赋值生成选择器 |
| [E9、E9b、E10、E24](connect/) | 老方法重复调用会出现 G0010、G0005。未接时 G0066 可降级。隐式条件触发 G0005 或 G0006。条件调用常使能方法可能只报 G0015 并丢失使能条件 |
| [E11](clocks/E11ClkArg.bsv)、[E21a–d](clocks/) | `Clock`、`Reset` 参数产生 `CLK_c2`、`RST_N_r2`。默认线网可能引入 G0119 或 G0118。改用 `noReset` 后可去掉 `RST_N`，去掉时钟仍可能报 G0066 |
| [E17a–d](connect/) | 检查跨实例、内联路径和互斥条件形成的结构环，核对 G0032 不可降级。E17c 对照有无 BVI `path` 的结果，另用 Verilator 检查 UNOPTFLAT |
| [E18a、E18b、E19](names/) | 旧内部名冲突可能导致用户实例改名，扁平名冲突报 T0017。循环实例生成 `r_0`、`r_1` 等名字 |
| [E20Lib、E20Use、E20bUse](header/) | 缺接口、缺字段导出分别报 T0010、T0139。类型推断不出报 T0035，标注接口可解 |
| [E23a–c](params/) | 原语法已支持连续调用 `f(a)(b)`，拒绝 `mkReg#(0)`。手写类型代理可在 `replicateM` 中固定类型实参 |

#### 1.2.2 原生回归

[`native.exp`](native/native.exp) 核对诊断编号、实际端口和位范围。

| 用例 | 已覆盖的检查 |
|---|---|
| [NativeLocal](native/NativeLocal.bsv)、[NativeExport](native/NativeExport.bsv)、[NativeLocalTB](native/NativeLocalTB.sv) | 简写、导出、无额外握手、保留 `r_reg`、复位与使能。穷举 65,536 对输入，对照分段读写、位循环、向量和结构体 |
| [NativeNoPkg](native/NativeNoPkg.bsv)、[NativeNoPkgLib](native/NativeNoPkgLib.bsv) | 两个文件都不写 `package`：包名取文件名，`-u` 按包名找到 `NativeNoPkgLib.bsv`；生成的 `MkNoPkgAddIfc` 随全部定义导出，可用于接口标注；具体化的 key 为 `NativeNoPkgLib::mkNoPkgAdd\|w=8`，名字按 key 算出；编译无告警 |
| [NativeFacadeUse](native/NativeFacadeUse.bsv)、[NativeFacadeRelay](native/NativeFacadeRelay.bsv)、[NativeFacade](native/NativeFacade.bsv)、[NativeFacadeLib](native/NativeFacadeLib.bsv) | [门面包转出新语法模块](syntax.md#43-生成的接口类型)时自动转出生成的接口和字段。按名转出、整包转出、显式补写接口、两层转出均可用。泛型模块支持推断、`let u <- mkBar#(8);` 和接口标注，key 仍为 `NativeFacadeLib::mkBar\|w=8`。转出的别名 `mkBar8` 和门面包定义的 `mkLocal8` 都用 `MkBarIfc#(8)`，各自的 key 保留定义包。只导出别名时调用 `mkBar` 报 T0004。只导出其他模块或同名老语法包装模块时，引用 `MkBarIfc` 报 T0007 |
| [LineEndLib](header/LineEndLib.bsv)、[LineEndUse](header/LineEndUse.bsv)、[LineEndErr](header/LineEndErr.bsv) | [包的导入与导出](syntax.md#43-生成的接口类型)覆盖一行多项、行尾有无分号、下一行以属性开头和文件结束。9 个折行用例报 P0229，涉及关键字、`::*`、`(..)`、逗号列表和分号。5 个同行多条用例报 P0230，包括有无分号、两条导入、两条导出和两种混排顺序。漏写逗号报 P0005。逐项核对错误码、位置和提示。[makedepend](../bsc.bluetcl/packages/makedepend/makedepend.exp) 的 `SYNTAXERROR` 用例也检查 P0230 |
| [NativeLocalErrors](native/NativeLocalErrors.bsv)、[NativeMissing](native/NativeMissing.bsv) | 重名、非法遮蔽、手写根方法、运行时分支驱动（G0132）、隐式条件（G0133）。先读后驱动的 4 种写法编译通过。重复驱动（G0129）检查交集 `y[3:2]` 和前次位置，检查 `-unspecified-to 1` 下显式 `?` 与缺失位的区别。组合接口字段 `si.ready` 与基本端口 `si_ready` 扁平名相同报 T0161，带下标的 `ci[11].x`、两级下标 `cv[1][11].x` 和子接口 `o.a.b` 同样指出双方路径。参数写在模块名之后报 P0225 并给出正确写法；端口列表中写 `inout` 报 P0225，说明不支持双向端口 |
| [NativeWire](native/NativeWire.bsv)、[NativeWireLib](native/NativeWireLib.bsv)、[NativeScopes](native/NativeScopes.bsv)、[NativeWireTB](native/NativeWireTB.sv) | 新旧父模块、跨包实例、别名、接口参数、普通字段更新、静态循环累加 2 和 5、动态选读。仿真 512 组 |
| [NativeWireErrors](native/NativeWireErrors.bsv) | 端口调用、左值方向、重复驱动（G0129）、动态下标与运行时条件的区别、G0134 的开关 `-warn-unread-instance-output` 和 G0032 连线来源。规则和旧方法中先读后驱动合法；只在方法中读取的实例输出不报 G0134，读到的值未被使用的仍报。老语法模块中条件为运行时值的 `for`、`while` 驱动端口报 G0132，静态循环正常展开 |
| [NativeParams](native/NativeParams.bsv)、[NativeParamsTB](native/NativeParamsTB.sv) | 跨包显式类型实参、推断和标注、模块表达式、静态循环及分段读回。仿真 256 组 |
| [NativeParamErrors](native/NativeParamErrors.bsv)、[NativeParamClocks](native/NativeParamClocks.bsv) | 未声明或遗漏类型、动态值参数、函数读取路径（先读后驱动合法）、时钟复位次序和默认域。漏传、传反和按端口连接分别报 T0108、T0020、T0016 |
| [NativeClassic](native/NativeClassic.bs)、[NativeClassicLib](native/NativeClassicLib.bsv)、[NativeFinal](native/NativeFinal.bsv) 的 `WRITE_INST` | Classic 包实例化原生模块（直接实例化和经 `replicateM`）各报一次 T0160。BSV 规则中用 `<=` 写实例端口报 P0226，提示改用 `assign`，不再报出内部类型 `InputPort__` |
| [NativeNames](native/NativeNames.bsv)、[NativeRange](native/NativeRange.bsv)、[NativeScopes](native/NativeScopes.bsv) | [内部名](syntax.md#51-端口寄存器和名字)：读输入 `x` 和 `output reg cnt` 的临时信号名为 `x_BIT_0_CONCAT_x_BITS_1_TO_0___d4`、`IF_cnt_BIT_0_THEN_x_ELSE_1___d4`，不出现 `_w_wget` 和 `cnt_reg_`；写入信号为 `cnt$EN`、`cnt$D_IN`。`output reg r` 与用户声明的 `r_reg` 共存时，前者为 `r$D_IN`，后者保留 `r_reg$D_IN`（[NativeOutputReg](native/NativeOutputReg.bsv)） |
| [NativeOutputRegClash](native/NativeOutputRegClash.bsv) | `-inline-reg`、`-no-inline-reg` 和 `-remove-dollar` 下，`cnt$EN`、`cnt$D_IN` 与输入端口重名各报一次 G0150。组合接口字段扁平化后与 `ctrl_cnt$EN` 重名、输入端口与中间信号 `cnt_reg$EN` 重名也报 G0150。`cnt$EN_next` 和 `cnt_D_IN` 可正常使用 |
| [ClockOutputReg](clocks/ClockOutputReg.bsv) | `output reg` 有初值时按 `` RST_N == `BSV_RESET_VALUE `` 同步复位，无初值时不复位；额外的 `Clock`、`Reset` 参数不影响它；父模块 `reset_by r2` 连到它的复位参数端口 `r2`，`noReset` 接 `` !`BSV_RESET_VALUE ``；`-reset-prefix RSTX` 同时改默认复位的端口名和复位条件，复位参数仍是 `r2`；`mkRegA` 加普通 `output` 得到异步复位 |
| [ClockNoReset](clocks/ClockNoReset.bsv) | `no_default_reset` 的模块中，不写初值的 `output reg` 和 `reg` 照常编译，没有 `RST_N`；给它们写初值时在声明处报 P0225，指出是哪个端口或寄存器，不再报暴露内部名 `cnt_reg` 的 G0119 |
| [ClockNoPin](clocks/ClockNoPin.bsv)、[ClockNoPinErr](clocks/ClockNoPinErr.bsv) | `no_default_clock` 的原生模块没有 `CLK` 引脚：纯组合模块为 `mkNoPinAdd(a, b, sum)`；时钟父模块实例化时不连 `CLK`；无引脚模块中可再实例化无引脚模块；带时钟参数的模块为 `mkNoPinMixed(c2, r2, a, y)`，`c2` 域的寄存器照常工作；各具体化同样没有引脚；只写 `no_default_clock` 时保留 `RST_N`；老语法测试平台驱动它，Bluesim 与 Verilog 仿真输出相同。只有输出的这种模块作 Bluesim 顶层时照常有时钟，`-m 3` 正常结束。`output reg`、`reg`、调用 `$display` 的规则、带 `CLK` 的子模块各报一次 G0149，并指出是哪一个 |
| [NativeConnect](native/NativeConnect.bsv)、[ClockDrive](clocks/ClockDrive.bsv) | 驱动实例输入的内部规则按端口命名：`connect_us_0_a`、`connect_us_1_ci_0_x`、内联模块中的 `connect_p_u_a`，调度信息中不再出现 `_port_connect_N`。从另一时钟域驱动实例输入只报一次 G0007，指出端口 `u.a`，不暴露内部规则 |
| [NativeBasicConnect](native/NativeBasicConnect.bsv) | [`<>` 连接基本端口](syntax.md#55-基本端口的连线)：四种方向（本模块输入到实例输入、实例输出到实例输入、实例输出到本模块输出、本模块输入直通本模块输出）写成 `<>` 与写成 `assign` 生成的 `mkWire.v` 逐字节相同，两端全部对调后仍相同；`mkFan` 中一个本模块输入驱动两个实例输入、一个实例输出驱动一个实例输入和一个本模块输出；静态循环和条件中连接、实例的类型参数由连线推断；老语法综合根用 `<>` 连接两个实例，并能编译到 Bluesim。两端都提供值、两端都被驱动、一端是表达式、数据类型不同报 T0162，与 `assign` 重复驱动报 G0129，`output reg` 报 P0226，条件端口不存在报 G0143 |
| [NativeFinal](native/NativeFinal.bsv) | 先读后驱动（本模块输出、实例输入、同一端口的不同位）、驱动后静态使用折叠为常量、展开期提前使用报 G0130、模块内组合环（整端口和按位）报 G0032 并列出各段的驱动位置、`=` 驱动和 `assign` 误用报 P0226、老语法父模块使用 `assign`。[`check_shuffle.py`](native/check_shuffle.py) 把 7 条驱动按 10 种顺序排列，分别编译并仿真全部 256 个输入，结果都与最终值模型一致 |

#### 1.2.3 端口、参数和读取检查

- **[整体驱动](impl.md#152-动态读取与动态驱动)**　[NativeRange](native/NativeRange.bsv) 中 `mkRangeUnion` 令 `t = tagged Wide x`。遍历 `x` 的全部 256 种取值，本模块输出、实例输入、单字段和整组连线均得到 `pack(t) = {1'b0, x}`。`Either` 和嵌套结构体也与各自的打包结果一致。`?` 覆盖全部 9 位，不检查其具体数值。
- **自定义打包**　[NativeBoundary](native/NativeBoundary.bsv) 中 `Coupled` 的最低位同时依赖 `a` 和 `b`。两种分写顺序都报 T0159，整体赋值合法。`Encoded` 的字段 `f` 可独立替换，但 `f[2]` 控制低两位的编码，因此允许整字段赋值，拒绝在该字段内拆写。
- **[别名与部分应用](impl.md#151-读取得到最终值)**　[NativeReaders](native/NativeReaders.bsv) 及其引用的 [NativeReaderLib](native/NativeReaderLib.bsv)、[NativeReadRelay](native/NativeReadRelay.bsv) 覆盖跨包别名、解构、部分应用、回调、函数容器、静态循环和未使用结果。其中 9 种写法把读取放在驱动之前，编译通过。另测 Classic 的 `map`、`zipWith`、`foldl`、`find`、`countIf`、空容器和运行时数据分支。
- **类型与作用域**　[NativeReaderTypes](native/NativeReaderTypes.bsv) 同时调用 8 位、16 位的泛型函数，覆盖后续使用确定位宽、嵌套函数、捕获接口、规则内局部函数及方法。[NativeReaderTB](native/NativeReaderTB.sv) 遍历 256 个输入，检查捕获的接口、加法结果、循环累加的 `3 × x` 和 16 位寄存器下一值。`mkReaderCapture` 另测按类型位宽选位、经别名调用、零参数值绑定和循环里的泛型调用；读取放在驱动之前的 5 种写法编译通过。
- **回调与闭包**　[NativeClosureReads](native/NativeClosureReads.bsv) 先保存捕获接口的回调（回调和闭包分别定义在 [NativeCallbackBox](native/NativeCallbackBox.bsv)、[NativeClosureLib](native/NativeClosureLib.bsv) 中），回调在调用处读取端口。两个后端都编译通过，[仿真](native/NativeClosureTB.sv)遍历 256 个输入。
- **下标结果类型**　[NativeSelectable](native/NativeSelectable.bsv) 分别定义同名的 `Vector`、`List`、`ListN`、`Array`。标准容器按限定类型名识别。用户类型按 `PrimSelectable` 实例确定元素类型，读取放在驱动之前时，生成的 Verilog 与驱动在前时相同。
- **展开顺序**　[NativeOrdering](native/NativeOrdering.bsv) 对照端口实例在前、在后或不存在时的常量折叠。含用户副作用的非法动态分支应报 G0070，分支内的消息不得执行。
- **[混合参数](impl.md#171-哪些实例会独立生成)**　[`mkMixedVector`](native/NativeBoundary.bsv) 只读 `p[0].b`。若将运行时输入放进 `p[1].b`，仍报 G0135 并指出 `mkBoundary.m.p[1].b`。结构体和元组分别核对 `mkBoundary.m.p.b` 和 `mkBoundary.m.p.snd`。
- **动态读取和驱动**　[NativeRangeTB](native/NativeRangeTB.sv) 和 [NativeRangeRun](native/NativeRangeRun.bsv) 各检查 512 组输入，覆盖动态切片读取、稀疏候选、局部取反后的奇偶位分开驱动、实例读回、未选中补零和寄存器保持。另检查重复驱动和动态切片写入的诊断。
- **[端口名与调用语法](impl.md#141-值引用和类型实参)**　[NativeBoundary](native/NativeBoundary.bsv) 中 `if`、`case`、`rule` 的模式变量遮蔽端口均报 P0225。`(x)` 是分组，`x()`、`(x)()`、`x(0)` 和 `(u.y)()` 均报 T0159。局部绑定或返回相同接口的旧包装不能使用 `#(...)`，直接写 `NativeParamsLib::mkIdentity#(Bit#(8))` 通过。
- **从值实参推断类型实参**　[ParamsValues](params/ParamsValues.bsv) 中 `mkFilter(cs)` 由 `cs` 的长度推出 `n=3`，`cons(1, cons(2, nil))` 推出 `n=2`，`mkInit(4'd5)` 推出 `w=4`。无位宽的 `mkInit(5)` 报 T0163 并指出实例 `h` 和形参 `w`；`mkFilter#(4)(cs)` 与长度 3 冲突时报 T0020。
- **[自动补约束](impl.md#24-类型参数和值参数)**　[ParamsInfer](params/ParamsInfer.bsv) 中的泛型父模块 `mkPass`、`mkTwoLevels` 不写 provisos，编译器补上子模块 `mkCarry` 需要的 `Bits` 约束并逐层上传，生成 `mkCarry` 的 3 个具体化。用 `Integer` 实例化时在实例化处报 T0031，老语法父模块仍报 T0030。[ParamsDeep](params/ParamsDeep.bsv) 的 12 层泛型链一遍类型检查补齐约束（`-v` 只输出一次 `native module provisos`）；包内另有类型错误时，加 `-continue-after-errors` 也只报一次。

**动态驱动的两拍对照。** 两个后端都从寄存器复位为零开始，先写 `sel=0, x=8'h12`，再写 `sel=1, x=8'h34`。表中按 `{元素1, 元素0}` 显示本拍组合值和时钟沿之后的寄存器值。Bluesim 的检查规则在下一拍读取寄存器。

| 写法 | 第一拍 | 第二拍 | 检查点 |
|---|---|---|---|
| `assign lanes[sel] = x;`、`assign us[sel].a = x;` | `0012` | `3400` | 同时核对输出、输入读回和子模块输出 |
| `regs[sel] <= x;` | `0012` | `3412` | 只有选中的寄存器使能 |
| `stored[sel] <= x;` | `0012` | `3412` | `output reg` 的未选元素保持原值 |

`(x[2:0] & 3'b110) ^ 3'b011` 的候选位是 1、3、5、7。异或可能先被折叠为局部按位取反，核对取反子表达式的位宽，防止扩大候选范围。两个后端都检查偶数位能否另行驱动为 1。

#### 1.2.4 输出寄存器的逐拍对照

[NativeOutputReg](native/NativeOutputReg.bsv) 声明 `output reg #(8) q = 0`。默认设置和 `-no-inline-reg` 下都将 `q` 声明为 `output reg`，由[时序逻辑直接更新](impl.md#142-变量更新和端口驱动)，不生成 `assign q = ...;`。普通内部寄存器仍遵循内联选项。[Icarus 测试平台](native/NativeOutputRegTB.sv)在时钟上升沿后采样，按下列逻辑检查五拍，表中数据为十六进制。

```verilog
output reg [7:0] q;
always @(posedge CLK)
    if (!RST_N) q <= 8'd0;
    else if (en) q <= x;
```

| 操作 | `RST_N` | `en` | `x` | 手写对照 `q` | 默认设置 | `-no-inline-reg` |
|---|---|---|---|---|---|---|
| 复位优先于写入 | 0 | 1 | FF | 00 | 00 | 00 |
| 写入 | 1 | 1 | 12 | 12 | 12 | 12 |
| 保持 | 1 | 0 | 34 | 12 | 12 | 12 |
| 再次写入 | 1 | 1 | 34 | 34 | 34 | 34 |
| 再次复位 | 0 | 0 | 00 | 00 | 00 | 00 |

同时检查上一拍的值、本地读回、自定义 `Bits` 编码、同名内部实例、`bit_blast` 包装和独立时钟复位。

#### 1.2.5 Bluetcl 和端口包装

对 17 组设计的 39 个模块执行 `submodule ports`、`submodule porttypes` 和 `submodule full`，分别核对默认设置及 `-tcl-show-hidden`（第 2 批简化前实测）。33 个可与子模块定义对照的实例引脚名和类型一致，12 个带子接口的实例保留接口层次。例如 [`mkChain`](composite/Composite.bsv) 的实例 `a` 在 `si` 下保留 `x`，引脚 `si_x` 为 `Bit#(8)`。

- [native_ports.tcl](../bsc.bluetcl/targeted/port_types/native_ports.tcl) 检查 [`type full` 的成员分类](impl.md#131-模块头与字段)，覆盖基本端口、输出寄存器、向量和翻转接口，并用老语法接口 `Legacy` 对照方法成员。`module ports` 和 `module porttypes` 保留展开后的实际引脚名、方向及位宽。另在 Verilog 和 Bluesim 下查询 `mkLinkParent`，核对子接口向量、翻转方向及隐藏层次开关。
- [port_types.exp](../bsc.bluetcl/targeted/port_types/port_types.exp) 检查 `expandPorts.tcl` 生成的包装，覆盖仅含输出的模块、老语法模块的拆分结果和方向错误。[测试平台](../bsc.bluetcl/targeted/port_types/NativePortTypesTB.sv)按名称和位置连接，另仿真生成的 `include`。输入 `lanes_0=3`、`lanes_1=D` 打包为 `D3`，输出 `6A` 拆为 `parts_0=A`、`parts_1=6`。
- [expandPorts.exp](../bsc.bluetcl/packages/expandPorts/expandPorts.exp) 自动发现全部 15 个 `Test*.bsv`，调用仓库脚本，对照老接口的包装和 `include` 文件。覆盖嵌套向量、结构体、元组、零宽度、`ActionValue`、子接口及引脚改名。另用 32 组输入仿真 [Test11](../bsc.bluetcl/packages/expandPorts/Test11.bsv)，核对元组首字段位于高位。

**打包位序。** [`mkEncoding`](../bsc.bluetcl/targeted/port_types/NativePortTypes.bsv) 中 `Swap` 两个字段各 4 位，按 `{b, a}` 打包。`type full` 仍列字段，`type bitify` 返回 8 位 `BASIC`。外层 `Frame` 和标准 `Payload` 仍按声明展开。包装模块和 `include` 分别遍历 256 个输入，核对别名、标准字段和自定义位序。

#### 1.2.6 外部 IP 的组合环检查

[E17c](connect/E17c.bsv) 在手写方法对照之外，用原生端口模块 `mkBridge` 封装[外部加法器](connect/add_v.v)。端口 `a`、`b`、`y` 分别对应 `A`、`B`、`SUM`。父模块把 `u.y + 1` 接回 `u.a` 或 `u.b`，另一输入接 `x`。[connect.exp](connect/connect.exp) 对编译通过的用例调用 Verilator，连同外部 IP 检查生成的 RTL。

| BVI 声明的组合路径 | 反馈位置 | BSC | Verilator |
|---|---|---|---|
| 未声明 | 父模块接回 `u.a` | 通过 | UNOPTFLAT |
| 仅 `A → SUM` | 父模块接回 `u.a` | G0032 | 未运行 |
| 仅 `A → SUM` | 父模块接回 `u.b` | 通过 | UNOPTFLAT |
| `A → SUM`、`B → SUM` | 父模块接回 `u.a` 或 `u.b` | 均报 G0032 | 未运行 |
| `A → SUM`、`B → SUM` | 外部 Verilog 顶层接回 `a` | 通过 | UNOPTFLAT |
| `A → SUM`、`B → SUM` | 无反馈 | 通过 | 无组合环告警 |
| 无组合路径，改用寄存器输出的加法器 | 父模块接回 `u.b` | 通过 | 无组合环告警 |

仅声明 `A → SUM` 时，`mkBridge.v` 文件头只列出 `a → y`。补齐两条声明后列出 `(a, b) → y`。文件头反映 BSC 已知的路径，不能据此确认 BVI 声明完整。

以 `mkParent` 为顶层，在清单所在目录将外部加法器和生成的 RTL 一起检查。以下命令将 `UNOPTFLAT` 视为错误。

```bash
verilator --lint-only -Werror-UNOPTFLAT \
    --top-module mkParent \
    -f mkParent.vlist add_v.v
```

### 1.3 组合接口

#### 1.3.1 手写对照

[interface](interface/) 用显式子接口、手写检查和关联类型函数作为对照。

| 用例 | 检查点 |
|---|---|
| E12PortLib、E12Use | 跨包、`Vector`、`for` 展开后生成 `si_ready`、`co_1_valid` 等端口 |
| E12NoRst | `mkBypassWire(reset_by noReset)` 配合 `no_default_reset` 保留 `CLK`，去掉 `RST_N`。内部线网使用默认复位时报 G0119 |
| E13a–c | 手写默认值和检查演示未赋值告警接零、赋值前读报错。写输入字段报 T0016 |
| E18c | 父模块保留 `u$si_ready`、`u$co_1_valid`、`u$ci_0_x` |
| E22Flip | 手写关联类型函数可在类型检查时规约。旧包装路径综合时同时报 3 个 T0043 和 1 个 T0031 |

#### 1.3.2 原生回归

[`composite.exp`](composite/composite.exp) 核对负例的诊断编号及相应字段、路径或消息。

| 入口 | 已覆盖的检查 |
|---|---|
| [PortProtocol](composite/PortProtocol.bsv)、[PortChildren](composite/PortChildren.bsv)、[Composite](composite/Composite.bsv) | 跨包类型、嵌套向量、双翻转、显式泛型实参、交换 `<>` 两端。`mkGeneric` 两条实例在清单中共用一份 `mkSlice` |
| [CompositeInline](composite/CompositeInline.bsv)、[CompositeParent](composite/CompositeParent.bsv)、[CompositeTB](composite/CompositeTB.sv) | 引用参数内联、别名改绑、向量元素、分段驱动和动态读取。14 个顶层共核对 2,048 组输入，老语法父模块 `mkOldParent` 实例化原生模块 |
| [CompositeConnect](composite/CompositeConnect.bsv)、[CompositeErrors](composite/CompositeErrors.bsv) | `mkConnection` 的库导入、本地同名和未导入情形，类型、方向和长度。原生模块头中的老语法接口和手写端口实现报 T0159。检查动态目标、隐式条件、整组和切片重叠。读取放在驱动之前的 9 种写法编译通过，未驱动的位为零。`INFER_OWNER` 核对整组推断的归属：经函数结果或元组解构连接 `mkSlice` 时报 T0163，另有直接连线或经实例别名时推断成功 |
| [CompositeFlipped](composite/CompositeFlipped.bsv) | 泛型 `Flipped#(ifc)` 用 `Reg#(Bit#(8))`、函数类型或 `Bit#(8)` 实例化时，各报一条 T0031，说明 `Flipped` 需要原生端口接口并给出类型，不出现内部类 `Flip__`；用组合接口 `Link` 时编译通过 |
| [CompositeWarnings](composite/CompositeWarnings.bsv) | `-unspecified-to 1` 下只对未驱动位报 G0131 并补零。用 `-warn-unread-instance-output` 开启 G0134 后指出未读实例输出路径 |
| [CompositeDomains](composite/CompositeDomains.bsv)、[CompositeDomainsTB](composite/CompositeDomainsTB.sv) | 两个实例共享 `mkLaneBox` 的同一个具体化，独立接入时钟复位。核对 1,024 组流数据 |
| [CompositeStream](composite/CompositeStream.bsv)、[Icarus](composite/CompositeStreamTB.sv)、[Bluesim](composite/CompositeStreamRun.bsv)、[预期输出](composite/mkStreamRun.out.expected) | 两级缓冲在 4,101 个周期完成 1,773 次传输，暂停 1,444 个周期。核对数据顺序、暂停保持和排空 |

#### 1.3.3 整组推断与实际归属

- **[整组推断](impl.md#32-端口赋值变量改绑和整组连线)**　[CompositeInference](composite/CompositeInference.bsv) 中 `mkInferChain` 先连接两个泛型实例，再接已知端口，推断载荷类型和整个接口类型。`mkInferWords` 用 `=` 同时推断向量长度 2 和元素位宽 7。[仿真](composite/CompositeInferenceTB.sv) 遍历 16,384 组输入。`INFER_MISSING` 核对缺少的形参 `t`，`INFER_CONFLICT` 核对冲突字段 `u.so.x` 和 `b.x`。
- **端口归属**　[`mkOwnRoot`](composite/CompositeInference.bsv) 先将本地端口存入元组，再把变量改绑到实例。解构后的引用仍按本地端口检查。`mkEmptyGroups` 覆盖接口参数、嵌套空向量和动态选择。[`mkEmptyChild`](composite/CompositeInference.bsv) 同时含空向量 `a.elem` 和数据端口 `a_elem`，逐次核对 `sel` 传入与读回的值。空向量两端方向相同或元素类型不匹配时报 T0162。另测仅有空接口向量或零位宽端口的子模块，父模块读回零位宽结果，Verilog 和 Bluesim 各核对 256 个输入。
- **[接口提供者与方法返回值](impl.md#33-老语法方法返回值)**　[CompositeErrors](composite/CompositeErrors.bsv) 拒绝老模块直接或经方法返回手写组合接口，所用的老模块定义在 [PortOld](composite/PortOld.bsv) 中，结果类型在调用方代入实参后才确定。覆盖带参方法、`ActionValue`、翻转、向量、嵌套接口、方法自身的类型参数和经泛型函数转发的情形。[`mkFactory`](native/NativeParams.bsv)、[`mkOld`](specialization/SpecGraph.bsv) 和 [`mkForwardRoot`](composite/CompositeInference.bsv) 中嵌套的 `mkWrapper` 仍可转发实例的自动生成根接口。
- **动态整组连线**　[CompositeTB](composite/CompositeTB.sv) 核对 `mkSelectStream` 的正向数据和反向 `ready`，未选中的返回通道为零。

### 1.4 条件端口

[conditional.exp](conditional/conditional.exp) 共 120 项，另有一组 Bluetcl 检查。

| 用例 | 检查点 |
|---|---|
| [CondPorts](conditional/CondPorts.bsv) | `mkFoo(2, True)` 生成全部端口，`mkFoo(0, False)` 只有 `a`、`y`，父模块按实际引脚连接。同名同类型的端口合并为一个。两端都不存在的整组连接既不连接也不报错 |
| [CondClock](conditional/CondClock.bsv) | `mkCdc(c3)` 的 key 为 `CondClock::mkCdc`，有 `c2` 和 `q2`。`mkCdc(noClock)` 的 key 为 `CondClock::mkCdc\|c2=noClock`，生成 `mkCdc_3e22cf8b7302cfad`，没有这两个引脚 |
| [CondTypes](conditional/CondTypes.bsv) | 同名端口按类型参数取不同类型。input、output、`output reg`（含复位值）和组合接口的引脚位宽随实参变化。`mkWidths` 的 `if` / `else if` / `else` 分别生成 8、16、32 位的 `d`。`mkWidthsTop` 中两个独立 `if` 声明的同型 `x` 合并成一个引脚。规则中的 `if` 也能选到对应的声明。泛型父模块不写 provisos，`.bo` 中补上的约束写作 `Bits t1 n1` |
| [CondMore](conditional/CondMore.bsv) | 枚举比较 `mode == Fast \|\| mode == Turbo` 按实参选出端口，key 中写作 `mode=Fast` 等构造名。`valueOf(SizeOf#(t)) != 0` 在 `t` 为 `Bit#(0)` 时去掉 `d`、`q`。`mkRst(noReset)` 的 key 为 `CondMore::mkRst\|r2=noReset`，没有 `held` 和 `r2` |
| [CondRun](conditional/CondRun.bsv) | 以上模块分别在 Verilog 和 Bluesim 中运行 20 拍，逐拍核对输出 |
| [CondErrors](conditional/CondErrors.bsv) | 报 G0143 的情况：模块体读写不存在的端口、父模块驱动或读取不存在的端口、整组连接只有一端存在。条件不是展开期常量报 G0135。报 P0227 的情况：条件引用端口、同名不同类型的条件含值参数或不支持的运算（如 `valueOf(n) * 2 > 8`）、在条件不符处使用、条件写法不一致、方向不同。同一分支重复声明报 P0225 |
| [CondErrors](conditional/CondErrors.bsv) 的同名异型声明 | 未实例化的 `mkBad` 在声明时即报 P0227，指出两处声明。覆盖两个独立 `if` 的条件重叠、条件互补、同一 `else` 中的两个独立 `if`、外层和内层各声明一次，以及两条 `if` 经预处理后源码位置相同 |
| [cond_ports.tcl](../bsc.bluetcl/targeted/port_types/cond_ports.tcl) | `module porttypes`、`module ports`、`submodule ports` 只列实际引脚，`type full` 列出全部端口 |

**旧包复测。** 用修改前的编译器构建一个包，在两个独立的 `if` 中分别为 `n > 1` 和 `n < 9` 声明 8 位和 16 位的 `d`。新编译器解析源码时报 P0227。若父模块直接导入旧 `.bo`，取 `n = 4` 时仍能复现子模块输出 8 位、父模块连线 16 位的错误。升级时须[重编依赖库](syntax.md#111-升级步骤)。

### 1.5 独立生成

#### 1.5.1 手写对照

[E25A–D](specialization/specialization.exp) 用 `(* synthesize *)` 包装 [`mkWork`](specialization/E25Lib.bsv)。A 与 B 对照直接类型和 `Byte`、`TAdd#(2,2)`，统一包装名后比较正文。C 把 `k=3` 改为 `4`，核对复位值。D 在模块内计算 `1+2`，核对临时编号差异及归一化后的 RTL。

#### 1.5.2 方案 C 布局和性能

- **端口布局。** 在独立目录只生成 17 组设计的 `.bo`，按具体接口类型用 Bluetcl 的 `type full` 递归读取包签名。32 个纯原生、5 个混合模块共有 145 个原生字段，2 个零位宽字段不产生数据引脚。其余 143 个引脚的名称、方向、位宽、声明顺序和数据类型与 RTL 及 `module porttypes` 一致（第 2 批简化前实测，混合模块现已不再支持）。实例查询见[Bluetcl 和端口包装](#125-bluetcl-和端口包装)。
- **调度。** `feedback` 在 Verilog 和 Bluesim 下分别生成 `mkLane(k)`。父模块连接 `u.x = u.y;`。`k=0` 时子模块直通，报 G0032。`k=1` 时经过寄存器，编译通过。两者的端口声明完全相同。
- **综合路径。** `boundaries` 在两个后端之间来回切换。`-v` 按完整 key 显示 `mkA`、`mkStage` 和 `mkOffset` 的具体化走 `direct`。输入不变时再次执行 `-u` 不再展开；Bluesim 构建之后，Verilog 的 `-u` 也不重编。

**默认深度边界。** 用一条递归链构造长短相差一级的两条路径。Verilog 和 Bluesim 均在深度 64 通过，深度 65 的两种实例顺序均报 G0139，路径包含从 `n=63` 到 `n=0` 的全部 key。显式把深度上限改为 66（`-specialization-max-depth 66`）后，65 个不同子模块 key 仅触发一次默认阈值告警 G0140。

**重复实例。** 另测 256 级 32 位流水线。第 `i` 级调用 `mkStep(i % 64)`，每级将输入加上 `k+1` 后写入本级寄存器，顶层输出再加 2。清单含 64 个子模块和 1 个顶层，每个子模块实例化 4 次。告警阈值设为 63（`-specialization-warn-limit 63`），仅报一次 G0140。填满后的 1,025 拍逐拍比对，输出等于对应输入加 8,322。再次执行 `-u` 保留全部 RTL 的修改时间。

**完整编译计时。** 每组为一个原生顶层和 32 个不同子模块 key。先用 `-v` 单独核对路径和文件数。随后在空目录执行 `bsc -verilog -u -no-show-timestamps -g mkMain Main.bsv`，取 5 次中位数，编译器用 GHC 9.6.6 和 `-O2` 构建。重复 `-u` 表示在输入不变时立即重跑同一命令。第 1 批曾与按 key 生成临时包装的旧版交替对照，首编从 5.0–5.5 s 降到 1.3–1.6 s。

[计时脚本](specialization/benchmark.py)自动创建各组源码和临时输出目录。仅测当前编译器时执行以下命令。比较两个版本时追加 `--baseline /path/to/old/bin/bsc`，基线编译器也须支持原生端口和 `// key:` 文件头。脚本先逐个比较两版 RTL，再计时，不设耗时门槛。

```bash
python3 testsuite/bsc.autoifc/specialization/benchmark.py "$PWD/inst/bin/bsc" --runs 5
```

| 子模块边界 | 首编（s） | 重复 `-u`（s） |
|---|---:|---:|
| 固定 32 位，改变整数参数 | 0.800 | 0.050 |
| 位宽从 8 逐次增加到 39 | 0.695 | 0.050 |
| 8 位 `StreamIn` 与 `StreamOut` | 1.128 | 0.028 |

三组共 99 个模块，均直接综合。增量检查保留全部 RTL 的修改时间。耗时受主机负载影响，仅供比较上述样例。

#### 1.5.3 命名和增量编译

[`specialization.exp`](specialization/specialization.exp) 通过 [`check_files.py`](specialization/check_files.py) 枚举并运行 23 组文件检查，其中 7 组定义在 [`check_rebuild.py`](specialization/check_rebuild.py)，公用的编译和比较函数在 [`spec_support.py`](specialization/spec_support.py)。每组使用独立临时目录。下表也列出与基本端口、组合接口共用的用例。

| 用例或检查入口 | 检查点 |
|---|---|
| [基本端口](native/NativeBoundary.bsv)、[输出寄存器](native/NativeOutputReg.bsv)、嵌套接口 [`mkNested`](composite/Composite.bsv) | 原生实例直接综合。核对打包、自定义 `Bits`、零位宽、翻转、空向量和重复扁平名。输出寄存器保留时序逻辑。复测[子模块查询](#125-bluetcl-和端口包装) |
| 端口重名检查 | 组合接口的字段与另一个端口生成同一扁平名时报 T0161，并指出双方原始路径：[CompositeErrors](composite/CompositeErrors.bsv) 的 `COLLISION` 核对 `ci[0].x` 与 `ci_0_x`，[`mkBadPorts`](native/NativeLocalErrors.bsv) 的 `FLAT_COLLISION` 核对 `si.ready` 与 `si_ready` |
| [SpecClocks](specialization/SpecClocks.bsv)、[SpecContext](specialization/SpecContext.bsv) | 两组时钟复位共用 `mkClocked(…, 5, …)` 的定义，各实例独立接入时钟和复位。原生端口属于默认时钟域，据此选出的 `mkChosen` 实参分别为 3、9。`ModuleContext` 中实例化原生模块 |
| `effects`、[SpecEffects](specialization/SpecEffects.bsv)、[SpecValues](specialization/SpecValues.bsv) | `mkLog(3)` 和 `mkLog(1+2)` 共用一个模块，`mkLog(4)` 另生成一个，文件名都由 key 算出。`children.txt` 依次为 3、4，父文件为 `before`、`after`。重复 `-u` 无新增行。覆盖字符串、实数、向量、结构体、元组和 `Maybe`（`m=Invalid`、`m=Valid(3)`） |
| `recursion`、[SpecGraph](specialization/SpecGraph.bsv)、[SpecAttrs](specialization/SpecAttrs.bsv) | 核对递归具体化的[名字](syntax.md#83-命名)与子模块优先的清单。交换 `mkDeep` 长短路径的实例化顺序，深度限制为 2 时均报 G0139，并列出完整实例路径和各级 key。限制为 3 时均通过。复测内联递归环、G0138 和每个模块首次超限时的一次 G0140（`-specialization-warn-limit 1`），设为 0 时不告警。实例化了原生模块、带 `(* synthesize *)` 的老语法模块 `mkOld` 被 `mkAbove` 实例化时报 G0145；去掉该属性后 `mkOld` 内联到 `mkAbove`，`mkAbove` 直接实例化 `mkTree` 的具体化 `u_t`。`SpecAttrs` 中原生模块上的 `(* synthesize *)` 告警 G0136 并被忽略，不指定 `-g` 时不生成该模块；用 `-g` 选中并屏蔽 G0136 后生成该模块，只报一条被屏蔽告警数的 S0080 |
| `shared`、`hashed_names` | 同一 key 直接实例化或经 `mkStage` 间接实例化只生成一份定义。三种实例顺序下，各 key 的文件名都由 key 算出，与顺序无关；空目录与已有目录生成相同的模块。另一次编译的综合根共用目录时，同一 key 得到同名、同正文的文件。设计缩小后旧文件留在目录中，不出现在新清单。改变实参时核对仿真结果 |
| [`cross_package`](specialization/check_files.py) | 两个包用相同实参调用同名的 `mkOffset`，P 加 3，Q 减 3。按 P → Q → P、Q → P → Q、P → Q → P 连续编译，两包的 `mkOffset` 各自按 key 命名，与调用先后无关。核对完整 key、实例绑定和顶层输出，结果依次为 `x+3`、`x-3`、`x+3`。告警阈值设为 1 时，两包各有一个 key，不报 G0140 |
| `module_names` | `setModuleName` 由参数算出 `fifo_byte`、`fifo_w16`，子模块 `mkCore` 仍用默认名；写在子模块实例化之后或模块体末尾也生效。`genModuleName` 返回最终名。调用 `genModuleName` 之后再写、执行到两处、值不是展开期常量、不是普通标识符或是 Verilog 关键字时报 G0146。两个 key 同名或与默认名相撞报 G0141。无参数模块、别名、内联模块和老语法模块中告警 G0147，名字不变 |
| `fixed_names`、`occupied`、[SpecDollar](specialization/SpecDollar.bsv) | 使用最终 Verilog 名查重。固定名撞到默认名或外部模块时报 G0141。输出目录中同名的旧文件被覆盖，其他文件保持不变 |
| `implementations` | 设计内同 key 不同字典来源报 G0148 |
| `generation_options`、`filters` | 不带 `-u` 改深度和告警阈值后重新检查。切换 `-remove-dollar` 后核对子模块名、清单和重名诊断。按顺序执行多个过滤器，过滤失败报 G0121 |
| `sources`、`source_paths`、`source_positions`、`flipped` | 改动无关定义后正文不变。不同目录、综合根和源码路径生成相同的正文。修改类型类实现、字段位宽、包含文件或参与计算的源码位置时核对正文变化。重编不改变 `.bo` 字节和 `mkElastic` 的 RTL |
| `reserved` | 只在选中分支登记 BVI 外部模块名。BVI 名和用户模块名撞到默认名时报 G0141 |
| `cache_format` | 检查无综合根、仅二进制中间包、传递依赖和多路径导入时的格式检查 |
| `noinline`、`legacy_roots` | 同一包的 `module_plus2.v` 排在调用者之前；另一包的 `module_plus1.v` 只在它自己的清单中，删除后 `-u` 重编定义它的包。外部 `Fork` 不入清单。老语法测试平台 `mkTb` 实例化原生模块，Verilog 和 Bluesim 均链接仿真通过。同包和跨包实例化这样的老语法模块报 G0145，`.bo` 中记有 `NativeChildren`。单独编译、不含原生模块的老语法模块按外部模块处理，不入清单 |
| `parallel` | 验证独立输出目录并行编译及只读依赖共享 |
| `bluesim`、`boundaries`、`feedback` | 比较两个后端的模块名、综合方式和组合反馈诊断。`-v` 按完整 key 和实例位置列出各模块。Bluesim 构建之后，Verilog 的 `-u` 不重编。输出寄存器的两拍检查见[基本端口](#123-端口参数和读取检查)，五拍对照使用 [Icarus](#124-输出寄存器的逐拍对照) |
| [SpecDiag](specialization/SpecDiag.bsv) | 具体化中的展开错误按完整 key 和实例位置给出上下文 |

**连续重编（第 2 批简化前实测）。** 两个包各定义 `mkOffset`，分别对 8 位输入做加法和减法。用固定种子 2160 生成 26 次实例组合，覆盖空链、重复实例和多个参数。期间切换两个 RTL 输出目录、`-elab` 和 Bluesim。每轮检查编号及输入不变时的 `-u`，再遍历 256 个输入仿真。每三轮另在空目录生成一次，共 9 次清单和正文均一致。

**旧格式交叉检查（第 1 批实测）。** 两版 `bsc -v` 都显示 `2026.07-13-gd2a3319b`。旧版 `bsc-bo-20261216-5` 包由 `-u` 从源码重建，匹配各自的包后，两版 Bluetcl 都能读取对方的 `bsc-ba-20261216-3`。另测老语法测试顶层和两级原生子模块，交换三份 `.ba` 后，两个方向的 Bluesim 链接和 256 组输入仿真均通过。另用更早的 `bsc-bo-20260714-1` 和 `bsc-ba-20260712-1` 检查无源码依赖和旧展开文件，均报 S0005 并保留原文件。在干净目录从源码重新展开成功。

从仓库根目录执行 `python3 testsuite/bsc.autoifc/specialization/check_files.py --list` 查看当前组名。可用 `python3 testsuite/bsc.autoifc/specialization/check_files.py "$PWD/inst/bin/bsc" effects hashed_names` 运行指定组。

#### 1.5.4 模块别名和时钟复位顶层

| 用例 | 检查点 |
|---|---|
| [SpecAlias](specialization/SpecAlias.bsv) | `-g mkExample_w8` 只生成 `mkExample_w8`：文件头 key 为 `SpecAlias::mkExample_w8`，沿用目标的 `output reg`，实参 16 已代入，不产生 `mkExample` 的具体化。未选中的 `mkExample_w4` 不生成。`mkAliasTop` 同时实例化别名和同实参的直接调用，分别得到 `mkExample_w8` 和 `mkExample` 的默认名模块 |
| [SpecAliasUse](specialization/SpecAliasUse.bsv) | 另一个包只导入别名，随之得到目标接口，实例化 `mkExample_w8` |
| [SpecAliasClocks](specialization/SpecAliasClocks.bsv) | 直接选择只有 `Clock` 或 `Reset` 参数的目标时保留外部引脚和条件端口。别名 `mkClockOff`、`mkResetOff` 固定空实参后去掉对应引脚和条件端口。跨包别名 `mkFoo5` 固定 `noClock` 和整数 `5`，`mkBothOff` 通过类型别名和包级绑定固定时钟、复位与整数。四个别名保留各自的名字和 key，分别输出 1、2、5、7。父模块的清单包含四个子模块，Bluesim 编译、链接通过 |
| [SpecAliasErrors](specialization/SpecAliasErrors.bsv) | 目标不是新语法模块、少写类型实参、目标完全无参、在模块体内定义或右侧不是实例化时报 P0228。时钟实参 `c2` 未定义报 T0004，把 `noReset` 传给 `Clock` 报 T0020，少传一个值实参报 T0081。带属性报 P0027。实参不是展开期常量报 G0135，路径为 `mkBad.k` |
| [SpecRoots](specialization/SpecRoots.bsv) | 两种 `-g` 顺序下，展开期消息都按 `-g` 的顺序出现（`mkB` 定义在 `mkA` 之前）。两个根都出错时，默认只报 `-g` 中靠前的一个并停止，已生成的 `mkOk` 不写清单；加 `-continue-after-errors` 时两个错误都报出，`mkOk` 照常生成并写清单，出错的根不写清单；两个根共用的出错子模块只报一次 |
| [SpecRootClock](specialization/SpecRootClock.bsv) | 只带 `Clock`、`Reset` 参数的模块直接作顶层，生成 `c2`、`r2`。还带 `Integer` 参数时报 G0137。Bluesim 能生成 `.ba`；它有输入端口，链接为 Bluesim 顶层时报 G0062，与上游对 `always_enabled` 方法的限制相同；只有输出端口的 `mkRootOut` 可以直接链接 |

## 2. 遗留问题

这里只列尚未关闭的问题，已关闭的问题直接删除。评审过程和历史结论见原开发仓库 git 历史中的 `suggest.md`（评审对象为 `syntax.md`、`impl.md`、`report.md` 及分支 `autoifc` 相对上游 `d0ecddfd` 的全部改动，2026-12-17 初评，2026-12-18 至 2026-12-20 复核）；本仓库由导出的源码新建，没有这段历史。

- 分支 `autoifc` 的 v1.2 包含哈希命名、第 2 批遗留问题和本轮清理，提交前全回归 31 个套件 26,483 项通过、133 项预期失败、0 项意外失败。
- 分支 `autoifc`（曾名 `pr1`）在上游之上先放 4 个与本特性无关的修复，再合并原 `autoifc` 至 v1.2 的提交；端口树的遍历和 Prelude 协议的重构提交为 v0.1，即 `../pr/5-native-ports.patch`；本仓库没有单独的 v0.1 提交，从 v0.1.1（`c703e6d3`）开始。修改的起点和清单见[相对起点的修改](impl.md#9-相对起点的修改)，v0.1 的全回归见[当前回归](#11-当前回归)。
- 复查新语法代码结构后记下的问题已全部关闭（v0.2.2 起），已做的改动和有意不改的理由见 [impl.md 的代码结构的取舍](impl.md#111-代码结构的取舍)。

### 2.1 可选改进（记录，确认需要时再做）

- **原生模块中间信号的编号。** `变量名__h编号`、`表达式名___d编号`、`表达式名__q编号` 中的编号是展开器的堆单元号或定义计数，数值大，与该信号无关的改动也会让它移动，见 [syntax.md §5.1](syntax.md#51-端口寄存器和名字)。可在生成 RTL 前，只对原生模块把编号改为同名信号在模块内按固定顺序编排的小序号，如 `low__h264` 改为 `low__1`，保留 `__` 以免与用户的名字冲突。名字更短，编号只在同名信号的个数或顺序改变时才变。代价是一个改名处理和冲突检查，原生模块的 RTL 一次性改名，原生与老语法模块的命名从此不同。bsc.autoifc 中按 `___d[0-9]+` 匹配名字的两处检查不受影响。
- **上游老语法的 `__q` 编号在 `-u` 联编时不确定。** 老语法模块用 `aVeriQuirks`，`__q` 编号跟随字符串的登记顺序；同一个 `L.bsv`，单独编译与经 `bsc -u` 先编译依赖时生成的 `mkL.v` 中 `__q1`、`__q2` 对调（[impl.md](impl.md) 的"写出"一段）。这是上游已有的行为，不属于新语法；要修可让老语法也按拼写排序，但会改变上游部分期望文件中的编号。

- **下次更新 `.bo`、`.ba` 格式号时删除 `Prim.PrimPortSliceMask`。** 原语 `primPortSliceMask` 已删除，但 `.bo`、`.ba` 按 `PrimOp` 在类型中的位置编码原语，构造器暂时保留，以免改变其后原语的编码。
- **上游的表达式名会带上 `__h` 编号的残余数字。** `SignalNaming.dropGeneratedSuffixes` 用正则 `__[a-z][0-9]` 去掉被引用变量的编号后缀，只去掉一位数字，如 `i1__h590` 在表达式名中写作 `i190`。编号移动时这些数字也跟着变，按 [syntax.md §8.4](syntax.md#84-生成检查与增量编译) 归一时抓不到。改成 `[0-9]+` 会改变老语法的输出，属于上游的行为，暂不改。

- **真正没有时钟的原生模块（重新设计）。** 现在的 `no_default_clock` 只去掉 `CLK` 引脚，模块仍有逻辑上的默认时钟。要做到老语法那样真正没有时钟，输入端口须改用模块参数实现、输出用无时钟的值方法；父模块的实例输入也要改由驱动表给出参数，不再用 `connect_…` 规则。只对无时钟模块这样做会形成两套端口实现，长期维护和扩展成本高；若改，应把所有原生模块的输入统一改为模块参数，作为一次有计划的重新设计：先写设计文档，评估老语法互通、具体化、`.ba`、Bluesim 和 Bluetcl，再分步实施。

### 2.2 特性拆分提交（记录，提交时处理）

- 特性按主题（基本端口、组合接口、条件端口、独立生成）和命名分别提交。拆分要改写提交历史，提交前先征得同意。

### 2.3 编译性能

前端随模块规模超线性增长，老语法同样如此。约束合并已改为一次合并一组，路径分析只搜索能到达目标的节点；并行编译仍在研究。

- **测量用的设计。** 本节的老语法单模块 512 条规则、新语法单模块 512 个实例、砖头设计（`mkBrick`、`mkGroup`），以及并行方案估计所用的 33–73 个模块的合成设计，都是为这些测量临时生成的，只用于计时和剖析。它们不是编译器的功能，也不是测试用例，从未提交到仓库，也没有删除过；表中的数字是当时的实测记录，不能从仓库直接重跑。仓库中可以重跑的计时见 [§1.5.2](#152-方案-c-布局和性能) 的 `benchmark.py`。并行编译尚未实现，仍在研究，见下文的并行方案。
- **超线性的来源。** 单个模块含 N 个实例或规则时，只有实例或只有 `let` 时耗时线性增长，超线性来自规则（新语法中，每个实例输入的驱动也是一条内部规则）。改进前的剖析（`-prof -fprof-auto-top`，N=512）：
  - 类型检查的约束合并占总时间的 57.5%（老语法规则）和 48.3%（新语法）。原来的 `TCMisc.joinCtxs` 每次对全部谓词排序分组，却只合并一对重复谓词，再递归处理剩下的，近似 O(P² log P)。
  - 新语法的长组合链：`APaths.aPathsPreSched` 中 `findReachables` 对 514 个源点各做一次带路径的深度优先遍历，占 22.8%，随链长二次增长。这是逐个实例串成组合链的极端情形，已处理，见下文。
  - 调度约 10%，展开约 5%，解析约 8%（老语法）。
- **已改：约束合并一次合并一组。** [`TCMisc.joinCtxs`](../../src/comp/TCMisc.hs) 每次分组后合并各组全部重复谓词，`joinNeededCtxs` 重复调用到没有可合并的为止；每次合并的规则与原来相同。规则写成一条：剩余谓词保持输入顺序，同组内较早的谓词并入较晚的那个。没有选择"逐对合并、维护索引模拟原顺序"的做法：要多写 100–150 行，并长期模拟旧实现偶然的合并顺序。实测（新旧编译器各取 3 次的中位数，RTL 除版本行外逐字节相同）：

  | 设计 | 前端 | 全流程 | 加速 |
  |---|---|---|---|
  | 老语法单模块 512 条规则 | 8.82 → 3.61 s | 9.27 → 4.78 s | 1.94× |
  | 新语法单模块 512 个实例 | 5.97 → 2.31 s | 10.62 → 7.11 s | 1.49× |
  | 扁平砖头 1 组 × 256 块 | 3.01 → 1.44 s | 5.30 → 3.73 s | 1.42× |
  | 分层砖头 16 组 × 16 块 | 0.33 → 0.32 s | 2.44 → 2.50 s | 不变（在误差内） |

  全回归中只有 7 个类型错误的期望输出不同，已更新：缺少约束的错误中，错误码、位置和条数不变，列出的约束集合等价，变化的是先后、生成的类型变量名和可交换参数的写法（[syntax.md §11](syntax.md#11-兼容性与迁移)）。分层的小模块设计几乎不受益，它的瓶颈是模块数，靠并行。
- **已改：路径分析只搜索能到达目标的节点。** 调度前求紧急度时，每个 WILL_FIRE 节点都做一次带路径的深度优先搜索，走遍它能到达的全部节点，后面却只查其中的 CAN_FIRE 和值方法 RDY 节点；调度后求输入到输出的路径也一样。现在先在反向图上找出能到达这些目标的节点，只在它们之间搜索（[`GraphWrapper.findReachablesTo`](../../src/comp/GraphWrapper.hs)）。能到达某个这样的节点，就能到达目标，所以通往它的路径上的节点都在保留之列，搜索访问它们的顺序和得到的路径与原来完全相同。实测（v0.2.9 与改动后各取 3 次的中位数，RTL 逐字节相同）：

  | 设计 | 全流程 | 加速 |
  |---|---|---|
  | 新语法单模块 512 个实例（长组合链） | 6.70 → 3.12 s | 2.15× |
  | 老语法单模块 512 条规则 | 4.42 → 4.60 s | 不变（在误差内） |
  | 扁平砖头 1 组 × 256 块 | 3.59 → 3.37 s | 不变（在误差内） |
  | 分层砖头 16 组 × 16 块 | 2.37 → 2.30 s | 不变（在误差内） |

- 对并行编译的含义：两者互补。约束合并的算法改进针对大模块，以及单个模块的路径分析、调度，这些都是树枝并行覆盖不到的；树枝并行针对大量不同的小模块，这正是算法改进几乎无效的地方。
- 由许多小模块组成的设计（测量用的临时设计，见本节开头）：砖头模块 `mkBrick` 含一个寄存器和一条规则，值参数 `k` 各不相同，每块都是不同的 key；组装模块 `mkGroup` 实例化若干块，顶层再实例化若干组。实测（8 核理论上限按"前端 + 生成时间 ÷ 8"估计，关键路径只有一块砖头加一个组加顶层，可以忽略）：

  | 形状 | 模块数 | 前端（串行） | 生成全部模块 | 总计 | 8 核理论上限 |
  |---|---:|---:|---:|---:|---|
  | 16 组 × 16 块 | 273 | 0.31 s | 2.16 s | 2.47 s | 约 0.58 s，4.3× |
  | 32 组 × 32 块 | 1057 | 0.41 s | 6.90 s | 7.31 s | 约 1.27 s，5.8× |
  | 1 组 × 256 块（扁平） | 258 | 2.67 s | 1.76 s | 4.43 s | 约 1.4× |

  - 分层时，每个模块平均 6.5–8 ms，生成时间随模块数线性增长，树枝并行效果明显。树枝并行不限于中等规模的模块，大量各不相同的小模块同样受益，关键是各组装模块不能太大。
  - 扁平时，256 块挂在同一个组装模块下，这个模块的类型检查和它自身的展开、调度都是串行的，并行最多约 1.4×。
  - 砖头完全相同时只有一个 key，只编译一次，没有多少工作可以并行。
  - 多进程方案不能每个 key 开一个进程：每块约 7 ms，而每个进程要先做 0.3–0.4 s 的包前端。要用常驻的工作进程池，每个进程只做一次前端、连续处理多个 key；按 8 个工作进程估计，16 × 16 约 0.9 s，2.7×。进程内多线程开销最小、最接近上限，但有驻留顺序和全局状态的问题。
- 并行方案（按上限估计）：S0 各综合根分别编译，用 `make -j`，不改编译器；S1 后端异步，1.06–1.2×；S2 展开串行、调度和后端并行，1.06–1.44×；S3 子树并行展开，1.14–3.1×（以上为 33–73 个模块的合成设计；由大量不同小模块分层组成的设计见上表，可达 4–6×）；P4 多进程具体化，子模块交给独立进程，父模块读 `.ba`。`Ord Id` 按驻留编号比较，进程内多线程会使驻留顺序不确定。已有三处输出与驻留顺序无关：`.bo` 中的关联类型缓存和字典绑定，以及原生模块 RTL 中 `__q` 临时信号的编号；其余按 `Id` 排序或遍历的输出没有逐一排查，所以进程内并行（S1–S3）代价很高。多进程（S0、P4）各有自己的驻留表，不受影响；输出文件已是先写临时文件再改名，多个进程共用输出目录时不会读到写了一半的文件。

### 2.4 检查提醒

- `bsc -v` 的版本号取自构建时的 HEAD，不标记未提交的修改。用工作区构建时，report.md 记录的版本号是上一次提交的；对外发布报告前，核对版本号与实际提交是否一致。

## 附录A 运行环境

### A.1 Linux

- 本次使用 GHC 9.6.6 编译工作区的 `bsc` 和 `bluetcl`，回归使用从源码重建的 129 个标准库 `.bo`。回归使用 DejaGnu、Expect、Python 3、Icarus Verilog 14.0 和 Verilator 5.022。命令见[当前回归](#11-当前回归)。
- 构建：在仓库根目录执行 `make -C src/comp install` 安装 `bsc` 和 `bluetcl`；这要求第三方库已经建好，新的克隆或导出的源码先按 [A.2](#a2-从新的仓库构建) 完整构建一次。回归读回中间文件用的 `dumpbo`、`dumpba`、`vcdcheck`、`bsc2bsv` 由 `make -C src/comp install-utils` 构建并装入 `inst/bin`；`install` 不更新它们，旧工具会读错或拒绝新格式的文件。改动 Prelude 或 `.bo`、`.ba` 格式号后，执行 `make -C src/Libraries install PREFIX=$PWD/inst` 重建标准库。编译器版本变化后执行 `make -C src/bluesim install`，否则 Bluesim 会多输出一条版本警告，`bsc.bluesim` 中的 `sysShowVersionTimestamps` 会失败；同时重建标准库，否则标准库中外部函数的 `.ba`（如 `rand32.ba`）记录的仍是旧版本号，Bluesim 链接时报 S0005，bsc.lib 中 Divide、SquareRoot 的 Bluesim 用例会失败。版本号取自构建时的提交，提交或 amend 之后都会变。
- 本机构建需设置下列环境变量，路径因机器而异：`PKG_CONFIG_PATH` 指向 Tcl 8.6 的 `pkgconfig` 目录；`GHC_PACKAGE_PATH` 指向 cabal 的包库，末尾保留 `:` 以继续使用全局库；`LIBRARY_PATH` 添加附加库目录。例如：

  ```bash
  env PKG_CONFIG_PATH=$HOME/.local/tcl-8.6.16/lib/pkgconfig \
      GHC_PACKAGE_PATH=$HOME/.cabal/store/ghc-9.6.6/package.db: \
      LIBRARY_PATH=$HOME/.local/lib make -C src/comp install
  ```
- 可选：重构后对照 RTL 时，可用 Yosys 等等价性检查工具比较新旧网表，结论不受中间信号名影响。本机未安装；目前的做法是与保存的基线 `../bsc-rtl/`（相对仓库根目录）逐字节比较，编译器或标准库换版本时先按 [syntax.md §8.4](syntax.md#84-生成检查与增量编译) 归一编号。
- 在 `testsuite/bsc.autoifc/` 运行 `make check` 可递归执行各子目录。只跑一组时在对应子目录执行 `make localcheck`。用 `make clean` 清理生成文件。
- 完整回归用测试套件自带的目标，在 `testsuite/` 下执行，说明见 [testsuite/README.md](../README.md)。

  | 目标 | 方式 |
  |---|---|
  | `make check` | 串行运行全部已启用的测试 |
  | `make fullcheck` | 先启用 `bsc.long_tests` 的全部长测试，再串行运行 |
  | `make -j N INIT=bsc checkparallel` | 每个 `.exp` 单独运行，最多 N 个同时进行。`INIT=bsc` 不能省，否则各 `.exp` 不初始化编译器 |
  | `make -j N fullparallel` | 同上，并启用全部长测试。不要加 `INIT=bsc`，这个目标自己传入 |

  - 本机没有 SystemC，要加 `SYSTEMCTEST=0`。中间文件读回要加 `DO_INTERNAL_CHECKS=1`，读回工具须在 `inst/bin` 中。`TEST_RELEASE` 默认为 `../inst`。
  - 这些目标先清理整个 testsuite。结果写在各目录的 `testrun.sum` 中，合计方法见[当前回归](#11-当前回归)。在某个套件目录执行 `make check` 时，先运行该目录，再运行子目录，日志中有两份汇总，统计时相加。
  - `fullcheck`、`fullparallel` 启用全部长测试后不会恢复，之后的 `make check` 也会运行它们，用 `make -C bsc.long_tests disable` 关闭。本次回归启用的就是全部长测试：`make -C bsc.long_tests MPEG4 conflict_free_large log2_loop`，共 5 个 `.exp`，见[当前回归](#11-当前回归)。`bsc.long_tests` 的 `make check` 不清理旧文件，更换 `.ba` 格式号后要先执行 `make -C bsc.long_tests clean`，否则旧 `.ba` 会触发 S0005。
  - 未安装 `showrules` 时，`bsc.showrules` 整组跳过。
- 手工编译原生顶层时，在用例目录执行 `bsc -verilog -u -g mkTop X.bsv`，将 `mkTop` 和 `X.bsv` 换成实际名称。改变 `-D` 宏定义或生成选项后，去掉 `-u`，按依赖顺序逐包重编。
- 负例以各目录 `.exp` 的选项和预期诊断为准。例如 [E15](body/body.exp) 传入 `-D DUPN=3`，[E17c](connect/connect.exp) 传入 `-D WITHPATH` 时预期编译失败。E17c 的外部检查在安装 Verilator 时自动执行，覆盖手写方法和原生端口。未安装时跳过外部检查。

### A.2 从新的仓库构建

2026-12-23 在本仓库中实测，本仓库由导出的源码新建。

- **源码。** Yices 的源码是子模块 `src/vendor/yices/v2.6/yices2`。克隆的仓库用 `git submodule update --init --recursive` 取得；从 `git archive` 导出的源码不带子模块，目录为空，`src/Makefile` 会报错，可以从已有的检出中导出同一提交：`git -C <已有检出>/src/vendor/yices/v2.6/yices2 archive f705557b | tar -x -C src/vendor/yices/v2.6/yices2`。用桩求解器时也要有这份源码，`src/Makefile` 只检查目录不为空。
- **版本号。** `git archive` 会把 `src/comp/update-build-version.sh` 中的 `$Format:…$` 占位符替换成导出时的提交和分支名（该文件设了 `export-subst`）。用导出的源码新建仓库时，要把占位符改回去，否则版本号一直是导出时的提交。仓库没有 tag 时，`git describe` 会打印 `fatal: No names found, cannot describe anything.`，不影响构建，版本号显示为 `untagged-g<提交>`。
- **第三方库要先建。** `src/Makefile` 的 `install` 依次构建 `vendor/stp`、`vendor/yices`、`vendor/htcl`，再构建编译器、标准库、Bluesim 等。单独执行 `make -C src/comp install` 时，第三方库还没有建好，会报 `No rule to make target '../vendor/stp/include_hs/*.hs'`。完整构建一次后，只改编译器时再单独执行它。环境变量同 A.1，`-j` 并行各目标，`GHCJOBS` 并行编译 Haskell 模块：

  ```bash
  env PKG_CONFIG_PATH=$HOME/.local/tcl-8.6.16/lib/pkgconfig \
      GHC_PACKAGE_PATH=$HOME/.cabal/store/ghc-9.6.6/package.db: \
      LIBRARY_PATH=$HOME/.local/lib make -C src -j8 install GHCJOBS=8
  ```

- **求解器的两种构建方式。** BSC 在调度时用 SMT 求解器判断规则的条件是否互斥（`DisjointTest`），优化时用它化简与或表达式（`AOpt`），运行时从 `inst/lib/SAT` 等目录动态加载 Yices 或 STP 的共享库，默认用 Yices。

  | 方面 | 官方默认：编译真正的求解器 | 桩求解器：加 `STP_STUB=1 YICES_STUB=1` |
  |---|---|---|
  | 依赖 | Yices 要 GMP 的开发包（`gmp.h`）以及 `gperf`、`autoconf`；STP 要 `flex`、`bison` | 不编译求解器，不需要这些依赖 |
  | 本机实测 | 本机没有 `gmp.h`，直接构建时 Yices 报 `fatal error: gmp.h: No such file or directory`。按下面的步骤从源码编译 GMP 后成功：GMP 用时 37 秒；在已编好编译器的基础上，补建 Yices 和 STP 用时 57 秒 | 成功：完整构建用时 143 秒（`-j8`、`GHCJOBS=8`） |
  | `inst/lib/SAT` 中的库 | 真库：本次构建的 `libyices.so.2.6` 1.9 MB（Yices 2.6.4，依赖系统的 `/lib64/libgmp.so.10`）、`libstp.so.1` 4.6 MB；官方发布版中分别约 1.9 MB、5.1 MB | 桩：`libyices.so.2.6` 36 KB、`libstp.so.1` 29 KB，Yices 的版本字符串为 `stub`，所有查询都返回空结果 |
  | 运行 | 安装目录自带可用的求解器，`inst` 可以整体搬到别处使用。`-sat-yices`、`-sat-stp` 都可选。实测清空 `LD_LIBRARY_PATH` 后两者都能编译，加载的是本仓库 `inst/lib/SAT` 中的库 | 编译器启动时检查所选求解器（`SAT.checkSATFlags`，Yices 的版本须以 `2.` 开头），桩通不过，每次编译都报 S0081。只有在 `LD_LIBRARY_PATH` 中先找到别处的真库时才能用 |
  | 适用 | 发布和独立使用 | 本机开发：只编译编译器、不编译求解器，构建快 |

  `inst/bin` 中的包装脚本把 `inst/lib/SAT` 加在 `LD_LIBRARY_PATH` 的**末尾**，设置了 `BLUESPEC_LD_LIBRARY_PATH` 时把它加在开头。本机的 `LD_LIBRARY_PATH` 以官方发布版的 `$HOME/.local/bsc-2026.10.03/lib/SAT` 开头，所以用桩构建的编译器（本仓库改用官方默认方式之前，以及 v0.3.0 之前开发用的仓库），实际加载的都是官方发布版中的真库（用 `LD_DEBUG=libs` 确认）；本报告的全部回归也是在这个环境中运行的。清空 `LD_LIBRARY_PATH` 后，同一个编译器在默认的 `-sat-yices` 和 `-sat-stp` 下都报 S0081。换一台机器或换一个环境使用桩构建的编译器时，要先提供真库，例如设置 `BLUESPEC_LD_LIBRARY_PATH` 指向它所在的目录；否则按官方默认方式构建。

- **按官方默认方式构建的步骤（本仓库实测）。**
  1. 准备 yices2 源码，见上文"源码"一条。
  2. 准备 GMP 开发文件。官方文档的做法是安装系统包，Fedora 一类系统为 `sudo dnf install gmp-devel`。本机没有 root 权限，软件源中也取不到 `gmp-devel`，改为从 GNU 官方站点取 GMP 6.2.1 源码，验证签名后装到私有目录。它与系统的 GMP 6.2.0 同属 `libgmp.so.10`，Yices 运行时链接的仍是系统的库：

     ```bash
     curl -fLO https://ftp.gnu.org/gnu/gmp/gmp-6.2.1.tar.xz
     curl -fLO https://ftp.gnu.org/gnu/gmp/gmp-6.2.1.tar.xz.sig
     curl -fLO https://ftp.gnu.org/gnu/gnu-keyring.gpg
     gpgv --keyring ./gnu-keyring.gpg gmp-6.2.1.tar.xz.sig gmp-6.2.1.tar.xz   # Good signature from "Niels Möller"
     tar -xf gmp-6.2.1.tar.xz && cd gmp-6.2.1
     ./configure --prefix=$HOME/.local/gmp-6.2.1
     make -j8 && make -j8 check && make install                              # check：175 项全部通过
     ```
  3. 之前用桩构建过的，先清理求解器的产物：`make -C src/vendor/stp full_clean STP_STUB=1`、`make -C src/vendor/yices full_clean YICES_STUB=1`。Yices 的源码目录里如有半途失败留下的中间文件，重新导出一份干净的源码。
  4. 不带 `*_STUB` 完整构建，用 `CPPFLAGS`、`LDFLAGS` 指向 GMP。安装了 `gmp-devel` 的机器不需要这两个变量：

     ```bash
     env PKG_CONFIG_PATH=$HOME/.local/tcl-8.6.16/lib/pkgconfig \
         GHC_PACKAGE_PATH=$HOME/.cabal/store/ghc-9.6.6/package.db: \
         LIBRARY_PATH=$HOME/.local/lib \
         CPPFLAGS=-I$HOME/.local/gmp-6.2.1/include LDFLAGS=-L$HOME/.local/gmp-6.2.1/lib \
         make -C src -j8 install GHCJOBS=8
     ```
  5. 构建读回工具：`make -C src/comp install-utils`（环境变量同上）。`make -C src install` 不构建 `dumpbo` 等工具，而 `DO_INTERNAL_CHECKS=1` 的中间文件读回和 [`check_files.py`](specialization/check_files.py) 的 `legacy_roots` 都要用到它们。
  6. 检查：`inst/lib/SAT` 中是真库；清空 `LD_LIBRARY_PATH` 后，`bsc` 在 `-sat-yices` 和 `-sat-stp` 下都能编译，`LD_DEBUG=libs` 显示加载的是本仓库 `inst/lib/SAT` 中的库。在本目录执行 `env -u LD_LIBRARY_PATH make check SYSTEMCTEST=0 DO_INTERNAL_CHECKS=1`，1,193 项全部通过。关闭内部检查后少 197 项，996 项全部通过。v0.3.0 加入新用例之前为 1,075 项（不加时 893 项），与此前用桩构建、在原环境中运行的结果相同。

### A.3 Windows（MSYS2）

本次未验证 Windows 构建和运行。下列步骤说明路径转换。

在 MSYS2 的 MSYS shell 中运行 `make`、`runtest` 和 `expect`。使用原生 `bsc.exe` 时，可在仓库外保存以下脚本，用 `cygpath` 转换 `BLUESPECDIR` 和 `BSC_OPTIONS` 中 `-i` 的路径。脚本使用 LF 换行。

```sh
#!/bin/sh
BSC_INST=/path/to/bsc/inst
BLUESPECDIR="$(cygpath -m "$BLUESPECDIR")"
export BLUESPECDIR
opts= conv=0
for w in $BSC_OPTIONS; do
  [ "$conv" = 1 ] && w="$(cygpath -m "$w")"
  conv=0; [ "$w" = "-i" ] && conv=1
  opts="$opts $w"
done
BSC_OPTIONS="$opts"
export BSC_OPTIONS
exec "$BSC_INST/bin/bsc.exe" "$@"
```

在 `testsuite/bsc.autoifc/` 执行以下命令。子目录的 `make localcheck` 使用相同参数。

```sh
make check TEST_OSTYPE=Linux TEST_MACHTYPE=x86_64 \
     TEST_RELEASE=/path/to/bsc/inst TEST_BSC=/path/to/bscwrap \
     CTEST=0 SYSTEMCTEST=0
```

[suitemake.mk](../suitemake.mk) 使用 Linux 或 Darwin 的配置。这里用 `TEST_OSTYPE=Linux` 选择测试配置，`TEST_RELEASE` 指向安装目录，`TEST_BSC` 指向包装脚本。`CTEST=0 SYSTEMCTEST=0` 关闭测试框架中的 Bluesim 和 SystemC 配置。[具体化文件检查](specialization/check_files.py) 仍会单独调用 Bluesim。

清理时执行 `make clean TEST_OSTYPE=Linux TEST_MACHTYPE=x86_64`。
