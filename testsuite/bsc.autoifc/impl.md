# 原生端口编译器实现

[前端架构](#1-bsc-原生端口前端实现架构) · [修改注意事项](#18-修改注意事项) · [基本端口](#2-基本端口) · [组合接口](#3-组合接口) · [条件端口](#4-条件端口) · [独立生成](#5-独立生成) · [编译流程与增量重编](#6-编译流程与增量重编) · [中间文件](#7-中间文件与持久化数据) · [文件格式](#8-包文件与展开文件格式) · [相对起点的修改](#9-相对起点的修改)

[语法与需求](syntax.md) · [问题与风险](report.md) · [验证清单](report.md#1-验证清单)

## 1. BSC 原生端口前端实现架构

### 1.1 从一条连线看前端

**用 `assign` 驱动端口，读取得到最终值。** 用户直接写 `input`、`output` 和 `assign`。编译器生成有方向的字段、接口值和模块操作。方案 C 在综合边界直接把原生端口接入 `IExpand`，沿用后端的调度和路径分析。原生模块的端口列表只含端口和组合接口，不含老语法子接口。

以 `TracePort` 中 `mkTop` 实例化 `add#(8)` 为例，跟踪源语句如何转换为端口操作。

```bsv
package TracePort;
module #(numeric w) add(input #(w) a, b output #(w) sum);
  assign sum = a + b;
endmodule

module mkTop(input #(8) x, y output #(8) sum);
  let u <- add#(8);
  let p = u;
  assign p.a = x;
  assign u.b = y;
  assign sum = u.sum;
  let check = u.a;
endmodule
endpackage
```

| 语句 | 实现效果 |
|---|---|
| `let u <- add#(8);` | 求出 `AddIfc#(8)`，请求 `TracePort::add\|w=8`，实例名为 `u` |
| `let p = u;` | 复制接口引用，保留原端口编号。此处没有读取数据 |
| `assign p.a = x;` | 驱动 `u.a` 的全部 8 位，记录赋值位置 |
| `assign u.b = y;` | 驱动独立的 `u.b` |
| `assign sum = u.sum;` | 用实例输出信号驱动本模块的普通输出 |
| `let check = u.a;` | 得到 `u.a` 的最终值，与驱动的先后无关 |

`add#(8)` 的模块体展开结束时，按[命名规则](syntax.md#83-命名)定名为 `add_2cc70062a7f45ff5`，在 `.vlist` 中排在 `mkTop` 之前。父模块生成 `assign u$a = x;` 和 `assign u$b = y;`。

### 1.2 编译流程和数据寿命

[主流程](../../src/comp/bsc.hs) 中，所有模块体都在解析时直接转换，端口列表中的 `interface T f` 一律按组合接口处理。取得导入包签名后，再检查 `T` 确实是组合接口。`assign` 在解析时就与普通赋值分开；左值路径中哪一段是端口，由正式类型检查按类型确定，解析阶段不做类型推断。

包级类型检查保留原始接口，实例展开时按具体类型选择综合路径。

```text
CVParser          模块头、根接口声明；finishModule 处理本模块端口，再转换普通赋值、分支和循环
readImports       导入签名，检查根接口重名
PortResolve       补对偶类型声明，检查组合接口的类型，为泛型数据叶子补约束
parseOps          解析运算符，随后建立主流程符号表
GenWrap / TCheck  保留包级检查和老语法包装；拆分 assign 左值，插入端口读取
IConv             保存原生模块的实例化入口和私有本体
IExpand / SpecPlan
  进入实例        IExpandParams 求实参，按完整 key 复用本次已完成的定义，否则展开
  展开模块体      遇到子模块时递归，返回后继续当前实例
  定名            执行到 setModuleName、调用 genModuleName 或模块体结束时，以先到者为准
  返回定义        完成端口检查、路径分析和调度，写出 RTL 和所需的展开文件
GenBin / SpecPlan 写出 .bo 和各综合根的 .vlist
```

| 数据 | 有效范围 | 主要内容 |
|---|---|---|
| `CSignature`、`IPackage` | 包之间，写入 `.bo` | 字段类型及属性、模块定义 |
| [`Layout`](../../src/comp/PortLayout.hs) 和 [`Boundary`](../../src/comp/PortBoundary.hs) | 一个具体接口 | 按接口树顺序生成引脚、模块端的投影及实例端的构造表达式 |
| [`NativePort`](../../src/comp/IExpandUtils.hs) | 一次展开中的具体端口 | 记录用途、名称、位置和时钟。驱动目标还记录位宽、当前驱动值、已驱动掩码、写入位置，以及是否有读取读到未驱动的位（`npPending`）。实例输出只需标记是否读过 |
| [`SpecPlan.Plan`](../../src/comp/SpecPlan.hs) | 一次包编译 | 按完整 key 保存已完成的定义及子树高度，另有供 G0140 使用的具体化计数、已占用的名字、本次生成的模块及其子模块名。每个根的活动路径独立 |

同一个 key 且类型类实例来源一致时可以共用模块定义。每次实例化独立登记端口，别名共享该实例的记录。`PortSink__` 中的整数只用于展开，不形成 RTL 寄存器，也不会把当前驱动表带到下一个包。

### 1.3 从声明识别端口

#### 1.3.1 模块头与字段

[`hasPortHeader` 和 `pNativeModule`](../../src/comp/Parser/BSV/CVParser.lhs) 根据起始 token 选择语法。`module mkX();` 仍返回 `Empty`。参数写在模块名之后、括号内是端口列表时，`paramsAfterName` 在分派前报 P0225。新头部生成包级 `ISInterface` 和 `ISModule`，分别带 `PINativeIfc` 与 `PPNativeModule`。后者保留类型和值形参的声明顺序。模块别名 `module 名字 = ...;` 的解析见 [§1.7.1](#171-哪些实例会独立生成)。

**生成接口的导出。** [`bsc.hs`](../../src/comp/bsc.hs) 从本包和依赖包的 `PPNativeModule` 建立模块到生成接口的映射。模块名带定义包限定，别名用 [`IConv`](../../src/comp/IConv.hs) 解析后的 `PPNativeAlias` 目标确定接口。[`genSign`](../../src/comp/GenSign.hs) 解析导出名、展开整包转出后，对每个导出的新语法模块或别名补入根接口及全部字段。接口有 `PIComposite` 时同时补入反向类型。显式导出的同一接口在映射中只保留一份。本包导出和多层转出都遵循[同一规则](syntax.md#43-生成的接口类型)。签名保留原定义包，未使用导入检查通过符号表的 `vi_pkg` 记录直接提供模块的门面包。

**包的导入与导出。** [`pImportExportList`](../../src/comp/Parser/BSV/CVParser.lhs) 解析逗号分隔的列表和可选的 `;`。`pImportItem`、`pExportItem` 返回语法项和末尾符号的位置。用分号或最后一项的末尾位置与关键字的文件、行号比较。若语句跨行，在第一个离开该行的 token 处报 P0229。再检查同行后续 token，遇到第二个 `import` 或 `export` 就报 P0230。同行还有其他内容时仍须写分号。判断依据是预处理后的 token 位置，完整的语句可以在 `` `include `` 文件末尾省略分号。规则见 [syntax.md §4.3](syntax.md#43-生成的接口类型)。

[`portField`](../../src/comp/NativePorts.hs) 生成 `CField`。输入用 `InputPort__#(T)`，输出和输出寄存器都用 `OutputPort__#(T)`。端口属性保留名称及常就绪、输入常使能等约定。组合接口保留声明类型。[Prelude 的定义](../../src/Libraries/Base1/Prelude.bs)包含打包数据的读或写操作及内部编号。普通数据读取的结果仍是 `T`。

**Bluetcl 成员分类。** [`interfaceFieldToHTclObj`](../../src/comp/TypeAnalysisTclUtil.hs) 用 `nativeDirection` 识别两个端口构造器。`type full` 返回 `input`、`output`，成员信息包含数据类型 `T`、字段名和属性。`method` 和 `interface` 保留原有格式。老语法方法也能省略握手，不能靠 `EN`、`RDY` 判断类别。

**包装脚本。** [`expandPorts.tcl`](../../util/bluetcl-scripts/expandPorts.tcl) 加载 `-verilog -elab` 生成的 `.ba`。[`mergeFields`](../../util/bluetcl-scripts/portUtil.tcl) 按接口成员名和向量下标递归匹配声明，再由 [`mergeTypesPorts`](../../util/bluetcl-scripts/portUtil.tcl) 遍历 `module ports` 的 `args` 和 `results`，用实际引脚名查 `module porttypes`。两个模块查询的格式保持不变。基本端口检查方向，老方法保留握手和全部结果。

**结构体编码。** [`genDefSign`](../../src/comp/GenSign.hs) 生成包签名、[`GenBin`](../../src/comp/GenBin.hs) 读写 `.bo` 时保留结构体的 `deriving(Bits)` 标记。[`type bitify`](../../src/comp/TypeAnalysisTclUtil.hs) 和包装脚本的 [`expandDataPin`](../../util/bluetcl-scripts/portUtil.tcl) 仅对已确认的标准编码展开字段。递归遇到自定义或无法确认的编码时，保留该类型的整体位宽，停止展开该层字段。

[`flattenPinList`](../../util/bluetcl-scripts/portUtil.tcl) 分开处理包装端口的声明顺序和拼接顺序。声明保留向量下标从小到大的顺序，按位置例化时不改变接口。拼接从高位到低位，按 [`packArray`](../../src/Libraries/Base1/Array.bsv) 的约定在每层向量内反转元素顺序。结构体和元组保留字段顺序，`Tuple2` 的 `tpl_1` 在高位，`tpl_2` 在低位。包装模块和 `include` 共用这一映射。

#### 1.3.2 导入后的端口检查

端口列表中的 `interface T f` 在解析时一律按组合接口转换。读入导入包的签名后，[`resolvePortTypes`](../../src/comp/PortResolve.hs) 先调用 `addCompositeTypes` 补对偶类型声明，再检查每个这样的端口：`T` 是老语法接口（含方法、老子接口或空接口）时报 T0159；`T` 为泛型时，由 `portContext` 为数据叶子补 `Bits` 等约束。这一步只查声明的类型，不推断表达式的类型，也不改动模块体。

### 1.4 类型检查与控制流

#### 1.4.1 值、引用和类型实参

[`TCheck.tryReadDesugar`](../../src/comp/TCheck.hs) 在需要数据的上下文调用 `readInput__` 或 `readOutput__`。传递或驱动端口时保留接口引用，内部用 `asIfc` 避免隐式读。解析器在消除[空调用语法](syntax.md#43-生成的接口类型)前检查本模块基本端口，字段解析时检查实例端口。`(x)` 可分组，`x()`、`(x)()` 和 `u.a(x)` 均报 T0159。普通变量与老语法方法沿用原规则。

[`pNativeActuals`](../../src/comp/Parser/BSV/CVParser.lhs) 把 `add#(8)` 的类型实参放进 `StarArg#(AddIfc#(8))`，经 `withIfcType__` 约束模块结果类型。省略整组实参时，直接字段和整组连线都可提供约束。默认化前检查仍未确定的类型形参。

**作用域和声明来源。** `if`、`case` 和 `rule` 中的模式变量与局部声明共用[端口遮蔽检查](syntax.md#52-端口驱动)。`#(...)` 先检查词法绑定，再由 [`nativeConstructor`](../../src/comp/PortTypes.hs) 核对模块与根接口的所属包。局部同名变量或返回同一接口的旧模块不能冒充原生声明，包名限定的直接调用仍合法。名字不是原生模块时由 `ParseOp` 报 P0005。

#### 1.4.2 变量更新和端口驱动

| 语句 | 如何处理 |
|---|---|
| `let p = u;`、`p = v;` | 声明或改绑局部接口变量 |
| `s.x = 1;`、`refs[i] = v.d;` | 普通结构体或局部向量更新，参加分支合并和循环传参 |
| `assign y = x;`、`assign p.a = x;` | 驱动本模块输出或实例输入，生成连续驱动；左值不是可驱动端口时报错 |
| `r <= x;` | 规则中的寄存器写入，服从原调度 |
| `assign u.d = src;`、`q <> src;` | 组合端口单向赋值或按字段方向连接 |
| `y = x;`（`y` 是端口） | 解析时报错，提示改用 `assign` |

`assign` 不更新任何变量，由 [`finishModule`](../../src/comp/Parser/BSV/CVParser.lhs) 原样交给 `imperativeToCStmts`、`cstmtsToCMStmts`。例如在下面的展开期循环中，`acc` 传给下一轮，`us` 不会改绑。`words` 为 2 和 3 时，两次驱动为 2 和 5。

```bsv
Bit#(8) acc = 0;
for (Integer i = 0; i < 2; i = i + 1) begin
  acc = acc + words[i];
  assign us[i].a = acc;
end
```

**`assign` 的左值。** [`TCheck`](../../src/comp/TCheck.hs) 把 `assign 左值 = 右值;` 当作专门形式检查：沿左值路径的类型逐段向下，遇到 `InputPort__`、`OutputPort__` 或组合接口时，前面的部分给出端口引用，后面的字段、下标和切片作用于端口数据。右值按所选部分的类型检查，最后生成 `portDrive__` 或整组连接操作。路径上没有可驱动的端口时报 P0226。

[`nativeModuleBody`](../../src/comp/Parser/BSV/CVParserPorts.lhs) 为本模块输入建立无复位的 `mkBypassWire`，普通输出创建 `PortSink__`，输出寄存器调用 `mkReg` 或 `mkRegU`。`lowerBlock` 在原位置插入驱动操作。最后 `portFinish__`、`finishGroup__` 取最终值并构造 `Cinterface`。

**静态条件检查。** `lowerBlock` 在含驱动或整组连线的 `if` 前插入 `portGuard`，条件不是展开期常量时报 G0132。原生模块的 `for` 改写为 `while`，每轮迭代前后检查条件。老语法模块中驱动端口的 `for`、`while` 同样改写；不驱动端口的老语法循环保持原样。

**输出寄存器。** [`pNativeModule`](../../src/comp/Parser/BSV/CVParser.lhs) 解析模块头时用 `PPOutputRegs` 保留声明为 `output reg` 的字段名。[`PortReg`](../../src/comp/Parser/BSV/CVParserPorts.lhs) 用 `Reg#(Bit#(SizeOf#(T)))` 保存打包值，初值先按 `T` 检查并打包。[`outputStorageView__`](../../src/Libraries/Base1/Prelude.bs) 为模块内读写提供 `Reg#(T)` 视图。输出直接接存储位，避免自定义 `Bits` 的解包再打包在输出上产生组合逻辑。

[`bindOutputRegs`](../../src/comp/AVerilog.hs) 在优化和端口重命名之后，沿输出定义及别名找到实际寄存器实例。它只移除这些端口的转接定义，把内部读回映射到同一端口。[`vInlineReg`](../../src/comp/InlineReg.hs) 据此选择初始化、复位和时序写入的目标，[`VAOutputReg`](../../src/comp/Verilog.hs) 输出 `output reg` 声明。其他读取该实例的输出仍为线网。零位宽不声明端口。

- 实例名只用于定位实际状态，不能按 `_reg` 后缀猜测归属。用户声明的 `r_reg` 保留原名。
- `-no-inline-reg` 只影响普通寄存器。输出寄存器仍由时序块直接写入。
- `bit_blast` 保留原名的打包模块，另生成带 `BB` 后缀的逐位包装模块。第 `i` 个引脚连接打包值的第 `i` 位，存储只在原模块中实现。

### 1.5 驱动、读取与展开检查

#### 1.5.1 读取得到最终值

- 读取本模块普通输出（`sinkValue__`）或实例输入（`readInput__`）时，[`readValue`](../../src/comp/IExpandPorts.hs) 对已驱动的位返回驱动值，对尚未驱动的位返回占位 `PrimPortFinal`，占位记下端口编号和位段，并把端口标为 `npPending`。每一位只驱动一次，所以已驱动的位读到的就是最终值。
- 展开期需要静态值时，即 `nfError`、`staticValue` 处，遇到占位报 G0130，指出端口和所用的位。
- 本模块接口展开后，`normalizePendingPorts` 把有占位的端口的驱动值规约为 NF。[`IExpandFinal`](../../src/comp/IExpandFinal.hs) 先把对占位的切片收窄到所读的位，再把每个占位换成相应位段的驱动值，未驱动的位为零（G0131）。替换前按位查环：同一端口不同位之间的引用不构成环，真正的环报 G0032，列出环上的端口和位，以及各段的驱动语句位置（取自 `npWrites`），报错位置为第一条驱动语句。没有占位的模块不经过这一步。
- 读取不再按语句位置检查，函数、闭包、回调和跨包调用中的读取都与普通读取相同。原有的读取检查投影全部删除，包括 `PortReads`、`PortBindings`、`PrimPortReader`、`PrimPortCall`、`markReadChoice`；老语法包和标准库不再改写。

#### 1.5.2 动态读取与动态驱动

[`splitPortPath`](../../src/comp/PortPaths.hs) 将访问拆成 `Field`、`Index`、`Slice`。[`drivePort`](../../src/comp/NativePorts.hs) 构造驱动操作：`portSink` 取得可驱动的端点，`portExtent` 生成两种掩码。候选位的并集用于检查覆盖和冲突，本拍选中的位用于组合赋值。`portUpdate` 生成数据更新函数，更新切片所需的旧值不算用户读取。

**打包位范围。** [`portFullMask__`](../../src/Libraries/Base1/Prelude.bs) 为[整体驱动](syntax.md#52-端口驱动)生成全宽掩码。对 9 位联合体，`assign y = tagged Wide x;` 和 `assign y = ?;` 都覆盖 9 位。对结构体字段，`portFieldMask__` 构造替换表达式，展开器用相互独立的旧值和新字段作符号输入。[`fieldLayout`](../../src/comp/PortRange.hs) 检查每个替换位在打包结果中的位置。无法证明范围独立时，报 T0159 并提示整体赋值。

[`possibleIndex`](../../src/comp/PortRange.hs) 根据零扩展、常量拼接、常量掩码、按位取反、常量偏移和条件选择排除不可达下标。表达式过深或无法进一步证明时，按类型和容器长度保守检查。只在访问端口时缩小候选范围，避免改变普通数组的调度表达式。

**动态下标。** [`portIndexMask__`](../../src/Libraries/Base1/Prelude.bs) 处理数据元素。对接口向量，[`IExpandPorts.candidates`](../../src/comp/IExpandPorts.hs) 遍历可达接口，`portTarget` 区分来源与目标，按实际端口编号合并同一次赋值中重复出现的候选。`driveTargets` 为每个目标生成选择逻辑。

例如 `assign us[sel].a = x;` 的两个候选实例分别接收 `sel == 0 ? x : 0` 和 `sel == 1 ? x : 0`。寄存器的 `<=` 沿用原写入路径，寄存器向量按选择信号产生写使能，单个向量寄存器则只替换选中元素。逐拍差异见[两拍对照](report.md#123-端口参数和读取检查)。

#### 1.5.3 驱动表和综合边界

[`registerFields`](../../src/comp/NativePorts.hs) 在模块体和老语法综合模块的包装中插入登记操作。直接综合的实例由 [`bindInstance`](../../src/comp/PortBoundary.hs) 重建接口并登记。`GState.nativePorts` 按整数编号记录本地待驱动输出、本地组合输入、实例输入、实例输出及对外暴露的端口。平坦的本模块输入可直接从内部线读取。

1. `drive` 和 `connectLeaf` 按 `portTarget` 的结果检查方向。[`driveNativePort`](../../src/comp/IExpandPorts.hs) 检查驱动范围、隐式条件和时钟域。已驱动位与本次掩码有交集时报 G0129。有隐式条件时报 G0133。合法时合并位值并记录位置。
2. 展开期需要静态值时遇到占位，报 G0130。结束时由 `warnUndriven` 对剩余位报 G0131，未覆盖位保持零。显式 `?` 走驱动路径。
3. [`finishInstancePorts`](../../src/comp/IExpand.hs) 将同一实例输入的驱动合为一条隐藏的无条件写规则，附 `RPNativeConnection` 保存来源。规则挂在模块一级（以 `_` 开头、被忽略的路径），按端口路径命名为 `connect_u_a`，不随实例内部的路径变化。时钟域已由端口检查报过，`convRules` 对带 `RPNativeConnection` 的规则不再检查一次。内联和单独综合共用此路径，无需降级 G0066。顶层外部输入不生成该规则。
4. [`WrapField`](../../src/Libraries/Base1/Prelude.bs) 把输入映射为接收打包数据的操作，输出映射为打包数据。[方案 C](#172-原生端口直接综合方案-c) 在 `IExpand` 直接构造相同的内部接口。基本端口无额外 `EN`、`RDY`，零位宽不产生数据引脚。手写的旧方法保留自己的握手。跨边界保留完整打包位，避免解包再打包时把 `Maybe` 未使用的载荷重新变成 `?`。

实例输出的读取经 `readOutput__` 中的 `primPortWatch` 标记，读到的值被求值时才算读过。G0134 在本模块接口展开后检查（`warnUnreadOutputs`），所以只在方法里读取的输出不会误报。

### 1.6 组合接口与整组连接

以 `ci[sel] <> u.si;` 为例，类型检查先约束两端的接口类型。展开时按具体布局拆成三个基本端口操作。`x` 和 `valid` 从选中的通道传给 `u.si`，反向的 `ready` 复用[动态驱动](#152-动态读取与动态驱动)，未选中的候选通道取 `False`。交换两端结果相同。

类型推断、归属检查与逐字段展开见[组合接口的实现笔记](#32-端口赋值变量改绑和整组连线)。

### 1.7 单根串行生成

#### 1.7.1 哪些实例会独立生成

[`IConv`](../../src/comp/IConv.hs) 给每个原生模块生成两个 `IDef`。原名绑定 `PrimNativeInstance`，`$body_模块名` 保存私有本体。这样经高阶调用、简化和跨包读回后仍能识别实例化入口。用 `-g` 选原生根时要求没有类型形参，值形参只能是 `Clock`、`Reset`。它们与子模块一样作为请求的 `nrWires` 传入，生成 `c2`、`r2` 等端口：展开原生模块时，[`IExpandUtils.nativeArgName`](../../src/comp/IExpandUtils.hs) 让时钟、复位参数以参数名为端口名，相当于老语法参数上的 `osc`、`reset` 属性；默认时钟和复位、门控端口仍按前缀规则。模板的属性中去掉了 `PPNativeModule`，`compileModule` 按 `SW.ports` 为原生模块补回这个标记，只传给展开器。老语法独立综合模块也可作为根。它可以实例化原生模块，但这样就只能作为综合根：[`SpecPlan.forParent`](../../src/comp/SpecPlan.hs) 记下这个根，写包时给它加属性 `PPNativeChildren`。它被另一个模块实例化时，`recordModule` 报 G0145。

**没有引脚的默认时钟。** 原生模块加 `no_default_clock` 时，[`iExpandModuleDef`](../../src/comp/IExpand.hs) 不去掉默认时钟，而是用 [`makePinlessClk`](../../src/comp/IExpandUtils.hs) 建一个没有引脚的默认时钟：模块信息中这个时钟没有端口（`(default_clock, Nothing)`），父模块按 `ClockArg` 把自己的时钟传给它，但不连任何线；模块内部的振荡信号以时钟名 `default_clock` 命名。下游有三处配合：[`getAPackageInputs`](../../src/comp/ASyntax.hs) 不把它算作 Verilog 输入，所以没有 `CLK` 端口；`make_vclockinfo` 的 `adjustInhigh` 跳过没有端口的时钟；Bluesim 展平层次时，[`SimExpand.pinlessClockWires`](../../src/comp/SimExpand.hs) 按时钟名找到子模块的这个时钟，把它并入父模块的时钟域；这样的模块作 Bluesim 顶层时，`simExpand` 照常为这个时钟生成时钟沿，否则仿真等不到时钟沿而卡住。模块里若有东西需要振荡信号，[`checkPinlessClock`](../../src/comp/bsc.hs) 报 G0149：在默认时钟域、模块信息中带时钟引脚的实例，以及调用系统任务的规则。老语法的 `no_default_clock` 是真的没有默认时钟；原生模块的输入端口是始终使能的动作方法，没有时钟就永远不会执行，所以这里只去掉引脚。真正没有时钟的做法见报告的[可选改进](report.md#21-可选改进记录确认需要时再做)。

**模块别名。** `pNativeAlias` 把 `module A = T#(...)(...);` 解析为无参的原生模块 `A`，并用属性 `PPNativeAlias` 记录目标 `T`。

- 读入导入签名后、类型检查前，[`checkNativeAliases`](../../src/comp/NativePorts.hs) 检查目标是否为原生模块、类型实参数量是否匹配，以及目标是否完全无参（P0228）。目标只要有类型形参或值形参，就可以固定实参。这里不按 `Clock`、`Reset` 等类型名筛选。实参的名字、类型和展开条件由普通实例化流程检查。
- IConv 把 `$body_A` 中对 `T` 的引用改为 `$body_T`，并把记录改为解析后的限定名。因此 `A` 的本体就是带实参的 `T` 本体，不产生包装层级。
- 生成时 `A` 沿用 `T` 的模块属性，包括 `PPOutputRegs`。
- `A` 没有类型形参，`prepareInstance` 不按 `A` 的形参核对接口实参。
- `A` 的 key 为 `包名::A`，按无参原生模块定名。只在 `-g` 指定或被生成的父模块实例化时生成。别名绑定的 `noClock`、`noReset` 在目标本体内生效，对应的额外引脚和依赖这些引脚存在的条件端口随之消失。直接对目标使用 `-g` 的规则不变，见 [syntax.md §8.1](syntax.md#81-综合根与实参)。

[`IExpandParams.prepareInstance`](../../src/comp/IExpandParams.hs) 在父模块中分开类型类字典与源码实参，归一化类型。直接实例化时，非空 `Clock`、`Reset` 作为独立连线按位置传入，空实参记入 key。接口**类型**实参进入 key。函数、模块或接口**值**参数使本体沿调用者内联。

**混合参数的静态检查。** `inspectParam` 按[值参数规则](syntax.md#42-模块参数)递归检查结构体、元组、向量与构造器载荷。`FreezeParam` 重建封闭常量，供独立生成和 key 计算使用。`CheckInline` 保留活的接口引用，仍检查相邻普通数据，包括未使用的元素。失败时 G0135 给出 `mkBoundary.m.p.b`、`mkBoundary.m.p[1].b` 等完整路径。

#### 1.7.2 原生端口直接综合方案 C

**执行模块体前选择一次综合路径。** [`NativeRequest`](../../src/comp/IExpandUtils.hs) 已包含具体接口 `nrInterface`、时钟复位形参 `nrWires`、属性 `nrPragmas` 和已绑定实参的 `nrBody`。用 [`compilePackage`](../../src/comp/bsc.hs) 中包含导入包完整签名的内部符号表 `internalSymt` 规约类型别名、`Flipped` 和关联类型，沿用 [`portShape`](../../src/comp/PortTypes.hs) 的分类。检查完整接口树，不能只看模块头的第一个端口。

| 实际综合边界 | 处理路径 |
|---|---|
| 基本端口、`output reg`、组合接口及其向量或翻转 | 从具体类型构造布局，直接进入 `IExpand`。`Clock`、`Reset` 参数仍按独立线网传入 |
| 内联实例 | 留在调用者的展开环境中，不分配独立模块名 |

[`build`](../../src/comp/bsc.hs) 将具体接口交给 [`PortBoundary.boundary`](../../src/comp/PortBoundary.hs) 构造布局。老语法综合根可以实例化原生子模块，原生模块内部也可以使用寄存器等旧接口。`-v` 输出 `native ports: direct <完整 key> at <实例位置>`。布局错误在执行模块体之前直接报告。

**一份布局，两处使用。** [`PortBoundary`](../../src/comp/PortBoundary.hs) 沿 [`PortLayout`](../../src/comp/PortLayout.hs) 的 `Basic`、`Bundle`、`Array` 一次生成两端的表达式。每个 `Pin` 保留原始路径、扁平名、方向、数据类型和打包后的类型。`getBitWidth` 查询实际 `Bits` 实例。接口向量逐元素展开，数据向量仍是一个端口。内部引用使用 [`encodePortPath`](../../src/comp/PortLayout.hs) 区分字段、下标和名字中的 `$`。例如空向量 `a.elem` 需要引用但没有引脚，可与数据端口 `a_elem` 共存。仅对实际产生的扁平字段名查重。

| 具体字段 | 子模块综合 | 父模块实例化 |
|---|---|---|
| `si.x`，`input Bit#(8)` | `si_x` 接收 8 位打包值，标记由外部驱动 | `u.si.x` 是独立的实例输入，接受 `assign u.si.x = v;` |
| `si.ready`，`output Bool` | `si_ready` 给出 1 位结果 | `u.si.ready` 是可读的实例输出 |
| `input Vector#(2, Bit#(4)) words` | `words` 是一个 8 位数据端口 | 按原数据类型访问 `u.words[0]` |
| `interface Vector#(0, Link#(Bit#(8))) links` | 没有数据引脚，保留接口节点和方向 | 保留 `u.links` 的归属，仍可检查整组连接 |

1. **准备定义。** [`SpecWrap.direct`](../../src/comp/SpecWrap.hs) 绑定已具体化的本体和时钟复位参数，保留原接口类型。复用 [`PragmaCheck`](../../src/comp/PragmaCheck.hs) 校验形参、物理端口名和属性。直接综合省去临时包及其符号表，局部表达式仍由 `evalCExpr` 检查。
2. **模块端。** [`iExpandModuleDef`](../../src/comp/IExpand.hs) 展开本体，执行 `expose` 登记外部端口，再调用 `finishInstancePorts`。顺序颠倒会把转发给外部的输入误报为未驱动。`project` 通过 [`WrapField`](../../src/Libraries/Base1/Prelude.bs) 产生内部 `ICMethod`，`expandPackedField` 和原调度流程处理就绪条件、线网和路径。零位宽使用空元组。无需生成 BSV `method` 声明。
3. **实例端。** [`PrimNativeInstance`](../../src/comp/IExpand.hs) 取回布局及最终 `VModInfo`，用显式和默认时钟复位创建扁平实例。`bindInstance` 逐层恢复原接口，调用 `bindInput__`、`bindOutput__` 为每个叶子登记新的端口编号。空向量用 `bindGroup__` 保留归属。各实例的输入驱动掩码、输出读取标记和时钟域相互独立。
4. **共用后端。** [`Synthesis`](../../src/comp/SpecWrap.hs) 统一保存原接口、属性、可选布局和完成动作。原生模块直接返回 `VModInfo`，老语法综合模块经 `GenWrap` 返回包装定义。`savePinTypes` 在模块端和实例端记录原始引脚类型，`.ba` 保留具体接口供工具查询。

**Bluetcl。** `submodule ports`、`submodule porttypes` 和 `submodule full` 共用 [`submoduleInterfaces`](../../src/comp/bluetcl.hs)。对原生实例，用 [`getModuleIfc`](../../src/comp/bluetcl.hs) 从已加载的子模块定义取得具体接口类型，再用 [`getSubmodPortInfo`](../../src/comp/bluetcl.hs) 结合实例实际引脚恢复接口层次。查询不依赖实例树中的包装节点，无需在父模块中额外保存每个实例的接口类型。老语法、原语和 BVI 保留现有兼容处理。核对[默认查询和显示隐藏层次两种模式](report.md#125-bluetcl-和端口包装)。

#### 1.7.3 一次深度优先遍历

[`IExpandParams`](../../src/comp/IExpandParams.hs) 在父模块中求出实参。[`SpecPlan.generate`](../../src/comp/SpecPlan.hs) 在入口检查路径，递归调用 [`compileModule`](../../src/comp/bsc.hs) 和 [`finishModule`](../../src/comp/bsc.hs)，返回可重复实例化的最终定义。父模块暂停期间，保留它的求值环境和打开的文件。

```text
进入请求
  检查活动路径中的重复 key、深度和实例来源
  已完成的 key   按本次深度复核子树高度，返回已有定义
  新 key         更新计数，压入活动路径
                 展开一次模块体
                 执行到 setModuleName 时定名
                 调用 genModuleName 时，若未定名，取默认名
                 每遇子模块就递归取得其定义
                 模块体结束时若仍未定名，取默认名
                 对当前模块做路径检查和调度，生成并写出 RTL 和 .ba，记录依赖
                 保存定义和子树高度，退出活动路径，返回定义
展开结束
  写出 .bo 和各综合根的 .vlist
```

- **共享子树。** 叶子高度为 0。当前节点高度取各独立子模块高度加 1 的最大值。内联层不增加深度。每个已完成的具体化记下子树高度及通向最深叶子的下一层实例名和 key。再次遇到同一 key 时检查 `当前深度 + 子树高度`。超限时沿记下的实例补全当前路径，统一报 G0139，列出各级实例名和 key。
- **调度与路径。** [`aPathsPreSched`](../../src/comp/APaths.hs) 按子模块的真实 `vPath` 检查反馈，BVI 引用其 `path` 声明。[`aPathsPostSched`](../../src/comp/APaths.hs) 在调度后算出本模块路径。子模块返回最终的 [`VModInfo`](../../src/comp/SpecWrap.hs) 和就绪条件。父模块使用其中的 `vSched`、`vPath` 和时钟复位信息。接口相同的两个 key 可能一个直通、一个经过寄存器。
- **生成与写出。** 每个模块在调度之前定名，所以生成 RTL 和 `.ba` 时用的就是最终名，写出后无需改写。子模块返回父模块时名字已经确定。每次编译整体重新生成，覆盖输出目录中的同名文件。编译失败时，输出目录可能只更新了一部分。

### 1.8 修改注意事项

| 修改位置 | 实现时需要保留的行为 |
|---|---|
| [`PortPaths`](../../src/comp/PortPaths.hs) 和 [`NativePorts`](../../src/comp/NativePorts.hs) | 新增字段或选择器时，在共同的路径表示上构造读写操作。本地输出与实例输入使用同一种范围表示，诊断与数据拼接共用区间边界。 |
| [`PortRange.possibleIndex`](../../src/comp/PortRange.hs) | 范围推导只能排除可证明不可达的下标，保留硬件中的原始选择表达式。驱动端口的切片边界必须在展开期确定（G0132），所以没有动态切片的覆盖范围要推导。 |
| [`IExpandPorts.indexMask`](../../src/comp/IExpandPorts.hs) | `Bit` 和 `Vector` 的元素 0 位于打包值低端。任意 `PrimUpdateable` 实例未必如此。扩展下标访问前要先确定打包布局。 |
| [`IExpandPorts.mergePortBits`](../../src/comp/IExpandPorts.hs) | 独立驱动的位段在合并后仍需独立求值。否则高位接入运行时信号后，低位常量也会被误判为动态值，无法用于展开期条件。 |
| [`TCheck`](../../src/comp/TCheck.hs) 的 `assign` 形式 | 左值路径按类型拆分。新增选择器时，同步扩展拆分规则和错误提示。 |
| [`IExpandFinal`](../../src/comp/IExpandFinal.hs) 的占位替换 | 占位记录端口和位段，替换前先把切片收窄到所读的位。新增驱动或选择形式时，要保证选择能收窄到具体位段，否则会把同一端口不同位之间的依赖误报为环。 |
| [`PortLayout.foldLayout`](../../src/comp/PortLayout.hs) | 遍历 `Layout` 树都用它：路径段、字段和下标的引用、接口值和向量值的重建都在这里，调用方只写基本端口和空向量这两种叶子上的动作，路径按需要用 `stepsPath` 写成字符串。整组操作、`<>` 的叶子列表和原生综合根都是它的调用方；综合根选择字段时加 `setInternal`，由参数给出。 |
| [`PortTypes`](../../src/comp/PortTypes.hs) 和 [`PortLayout`](../../src/comp/PortLayout.hs) | 推断与展开共用 `requiredRelation`。避免在类型尚未确定时按字段名猜测方向，或在类型确定后跳过实际引用检查。 |
| [`IExpandParams`](../../src/comp/IExpandParams.hs) 和 [`SpecKey`](../../src/comp/SpecKey.hs) | 增加参数类别时分别确定是否可内联、是否需要冻结、是否参与 key。混合容器中的引用和普通数据需分开处理。 |
| [`IExpand`](../../src/comp/IExpand.hs) 和 [`SpecPlan`](../../src/comp/SpecPlan.hs) | 在 `finishInstancePorts` 前登记外部端口。父模块使用已完成的子模块定义，保持每次实例化的独立身份。不要为获取调度结果而重跑模块体。 |
| [`SpecPlan.generate`](../../src/comp/SpecPlan.hs) 的定名 | 默认名只由 key 算出，不要引入依赖遍历顺序或其他模块的状态。`genModuleName` 和 `setModuleName` 经 `NativeService` 的 `nsModuleName`、`nsSetModuleName` 使用同一份定名状态，`genModuleName` 返回名字后不能再改。新增需要最终模块名的展开期原语时，同样调用 `nsModuleName` |
| [`CVParserPorts`](../../src/comp/Parser/BSV/CVParserPorts.lhs)、[`inferName`](../../src/comp/IExpandUtils.hs) 和 [`SignalNaming`](../../src/comp/SignalNaming.hs) | 新增实现端口的内部实例时，给实例名加 `IdPPortStorage`。新增为信号起名的地方时，同样把对这些实例的读取写成端口名，保持 RTL 名字友好（[syntax.md §2.1](syntax.md#21-基本端口)） |
| [`GenBin`](../../src/comp/GenBin.hs) 和 [`GenABin`](../../src/comp/GenABin.hs) | 调整持久化字段时更新 [`.bo`、`.ba` 的格式号](#81-当前文件头)，检查两种后端的生成、增量编译和链接 |

新增端口原语时，核对 [Prelude](../../src/Libraries/Base1/Prelude.bs) 的类型、[Prim](../../src/comp/Prim.hs) 的构造、前端生成的参数顺序和 [IExpand](../../src/comp/IExpand.hs) 的分派。

复查代码结构时已做的改动和有意不改的地方见 [§1.11](#111-代码结构的取舍)，修改相关代码时先看那里。

### 1.9 前端与展开器之间的约定

前端生成的代码通过 [Prelude](../../src/Libraries/Base1/Prelude.bs) 中以 `__` 结尾的端口类型和函数与展开器交互。函数再调用 `primPort*` 原语，由 [`IExpand.handlePrim`](../../src/comp/IExpand.hs) 展开。

**端口值。**

| 类型 | 字段 | 说明 |
|---|---|---|
| `InputPort__ a` | `portPut__ :: Bit n -> Action`、`inputId__` | 输入端口：写入打包值的动作和端口编号 |
| `OutputPort__ a` | `portGet__ :: Bit n`、`outputId__` | 输出端口：打包值和端口编号 |
| `PortSink__ a` | `portId__ :: Integer` | 端口编号：非负数是展开器登记的编号；`-1`（`unregisteredPort__`）表示没有编号，即登记前构造、输出收尾后或在实例边界重建的端口值；`-2`（`absentPort__`）表示条件端口在这组实参下不存在。展开器用 [`IExpandPorts.registeredPort`](../../src/comp/IExpandPorts.hs) 跳过这两种 |
| `PortGroupOp__`、`PortSide__` | 枚举 | 整组操作和连线两端的归属，与编译器的 `GroupOp`、`PortSide` 一一对应，按构造器序号解码 |
| `Flip__`/`Flipped`、`TIf__`/`TIf` | 关联类型函数 | 组合接口的翻转；同名不同类型的条件端口 |

端口值只由 `inputWithId__`、`outputWithId__` 构造。

**原语。** 共 21 个，在 [`Prim`](../../src/comp/Prim.hs) 中有同名的 `PrimPort*` 构造。`Prim` 中另有两个构造没有对应的 Prelude 原语：展开器内部的占位 `PrimPortFinal`（见[读取得到最终值](#151-读取得到最终值)），以及为保持编码暂留的 `PrimPortSliceMask`（见 [§1.11](#111-代码结构的取舍)）。

| 用途 | 原语 |
|---|---|
| 登记端口 | `primPortNew`（本地输出）、`primPortLocalInput`（组合接口的本地输入）、`primPortInput`、`primPortOutput`（实例的输入、输出）、`primPortExpose`（对外的端口） |
| 读写 | `primPortRead`、`primPortWatch`（标记实例输出已读）、`primPortDrive`、`primPortFinish`，以及计算驱动范围的 `primPortMask`、`primPortIndexMask` |
| 整组 | `primPortGroup`（按 `PortGroupOp__` 分配、收尾、登记、暴露或置为不存在）、`primPortConnect`、`primPortConnectLeaf` |
| 条件端口 | `primPortCondition`、`primPortGuard`、`primPortAbsent`、`primPortAbsentUse`、`primPortCast` |
| 检查 | `primPortParam`（实参须为常量）、`primPortLegacy`（老语法提供者） |

**谁生成哪些调用。** 编译器用 [`portCall`、`portId`](../../src/comp/NativePorts.hs) 按名字引用这些函数。同一种操作对输入、输出和组合端口各有一个函数，如 `bindInput__`、`bindOutput__`、`bindGroup__`；这类按端口种类的选择一律经 [`portFunction`、`portOp`](../../src/comp/NativePorts.hs)，名字只写在它的表 `functions` 中，调用处只给出操作（`BindFn`、`ExposeFn`、`AbsentFn`、`SinkFn`、`EndpointFn`、`LocalFn`、`ReadFn`、`PortFn`）和端口种类。

| 编译器模块 | 生成的调用 |
|---|---|
| [`CVParserPorts`](../../src/comp/Parser/BSV/CVParserPorts.lhs) | 模块体中的端口存储和取值：`newPortSink__`、`sinkValue__`、`portFinish__`、`outputStorageView__`、`newGroup__`、`finishGroup__`；条件端口：`portCondition__`、`portGuard__`、`absent*__`、`portCast__`；`assign__`、`connectGroups__`；`<>` 两端的本模块基本端口：`sinkOutput__`、`inputSource__` |
| [`CVParser`](../../src/comp/Parser/BSV/CVParser.lhs) | `checkPortParam__`、`setModuleName__`、`withIfcType__`、`connectGroups__` |
| [`TCheck`](../../src/comp/TCheck.hs) | 改写 `assign__` 为驱动（经 `drivePort` 生成 `portDrive__` 和掩码函数）；`connectGroups__` 的推断；读端口时插入 `readInput__`、`readOutput__` |
| [`NativePorts`](../../src/comp/NativePorts.hs) | `registerFields` 生成 `bindInput__`、`bindOutput__`、`bindGroup__`；`drivePort` 生成 `portDrive__`、`port*Mask__`、`inputSink__`、`outputSink__` |
| [`PortLayout`](../../src/comp/PortLayout.hs) | 整组操作的叶子：`localInput__`、`localOutput__`、`finishOutput__`、`bind*__`、`expose*__`、`absent*__`；整组连线：`connectLeaf__`、`connectGroups__`、`inputEndpoint__`、`outputEndpoint__` |
| [`PortBoundary`](../../src/comp/PortBoundary.hs) | 原生综合根的两端：`bind*__`、`expose*__`、`absent*__`、`inputSink__`、`outputSink__`、`portPresentBit__` |
| [`GenWrap`](../../src/comp/GenWrap.hs) | 老语法包装转发原生根接口：`exposeInput__`、`exposeOutput__`、`exposeGroup__` |
| [`PortTypes`](../../src/comp/PortTypes.hs)、[`ParseOp`](../../src/comp/ParseOp.hs) | `legacyResult__`；`withIfcType__` |

模块体中的三种端口语句，即 `assign`、`<>` 和静态条件下驱动的守卫，由解析器写成对 Prelude 名字的调用，后面的阶段按名字识别。名字只写在 [`NativePorts.statementName`](../../src/comp/NativePorts.hs) 中，构造用 `statementCall`，识别用 `isStatement`、`isPortStatement`（`AssignStmt`、`ConnectStmt`、`GuardStmt`）。其中 `assign__` 在 Prelude 中没有定义，只是解析器与 TCheck 之间的标记，TCheck 必须把每个调用改写为端口驱动或 `connectGroups__`。空向量没有端口编号，它的归属记在数组常量的标签上：[`IExpandPorts.markEmpty`](../../src/comp/IExpandPorts.hs) 用 `emptyLabel` 生成本模块或实例的标签，`emptySide` 读回；标签不指向任何函数。

### 1.10 常见扩展的修改点

| 扩展 | 要改的地方 |
|---|---|
| 新的端口原语 | Prelude 中声明 `primitive primPortX`；[`Prim`](../../src/comp/Prim.hs) 中加 `PrimPortX`，并在名字表中登记。`.bo` 按构造器序号（`writePrimOp` 用 `fromEnum`）编码原语，新构造要加在末尾，否则已有编号会变；[`IExpand.handlePrim`](../../src/comp/IExpand.hs) 中加分派；生成调用的模块按上表选择 |
| 新的诊断 | [`Error`](../../src/comp/Error.hs) 中加构造和 `getErrorText`，按含义选码：P0225–P0230 声明和写法，T0159–T0163 类型，G 码展开和生成；登记到 syntax.md 的[诊断码](syntax.md#112-诊断码)和本文的诊断表；在对应目录的 `.exp` 中加负例 |
| 新的选项 | [`Flags`](../../src/comp/Flags.hs) 加字段；[`FlagsDecode`](../../src/comp/FlagsDecode.hs) 加默认值、`externalFlags` 条目和 `showFlagsRaw`；更新 `testsuite/bsc.options` 中帮助和选项列表的 13 个期望输出 |
| 新的值参数类别 | [`IExpandParams.inspectParam`](../../src/comp/IExpandParams.hs) 决定是否须为常量、如何检查；[`SpecKey`](../../src/comp/SpecKey.hs) 决定是否进入 key 及其编码；见上文修改注意事项中 `IExpandParams` 一行 |
| 新的端口种类（如双向引脚） | 在 [`NativePorts.functions`](../../src/comp/NativePorts.hs) 中为每种操作写上新种类的函数名，`PortKind` 加构造器；新的端口值类型写进 `NativePorts.portTypes`，类型检查（`nativeDirection`）和展开器（`IExpandPorts.portReference`）都查这张表；调用处只需处理新种类在语义上的差别，如有无 sink 和 endpoint |
| 新的端口形状（如新的容器） | CType 层的 [`portNode`](../../src/comp/PortTypes.hs)，IType 层的 [`portReference`、`emptyPortVector`](../../src/comp/IExpandPorts.hs)，[`layout`](../../src/comp/PortLayout.hs)、[`PortBoundary`](../../src/comp/PortBoundary.hs)、[`portContext`](../../src/comp/PortResolve.hs) |
| 持久化的新字段 | [`BinData`](../../src/comp/BinData.hs)、[`GenBin`](../../src/comp/GenBin.hs)、[`GenABin`](../../src/comp/GenABin.hs)，更新[格式号](#81-当前文件头)，重建标准库 |
| 新的语句或端口声明写法 | [`CVParser`](../../src/comp/Parser/BSV/CVParser.lhs) 解析；[`CVParserPorts`](../../src/comp/Parser/BSV/CVParserPorts.lhs) 降级；`getFVIS`、`getUFVIS` 等在 [`CVParserCommon`](../../src/comp/Parser/BSV/CVParserCommon.lhs) 中的语句遍历要覆盖新语句；syntax.md 的[语法摘要](syntax.md#3-语法摘要)同步更新 |

### 1.11 代码结构的取舍

v0.1 的端口树重构之后，又复查了一遍新语法的代码。下表记录已做的改动和有意不改的地方，修改相关代码时先看这里。

| 内容 | 处理 | 理由 |
|---|---|---|
| `Layout` 树的三套遍历（`groupExpr`、`flatten`、`PortBoundary`） | 统一为 [`PortLayout.foldLayout`](../../src/comp/PortLayout.hs) | 递归、路径、引用和接口值的重建只写一处 |
| 按端口种类选择 Prelude 函数的 16 处 | 统一为 [`NativePorts.portFunction`](../../src/comp/NativePorts.hs) 的表 | 名字只写在表中，新增端口种类只加表项 |
| 端口语句 `assign`、`<>` 和守卫的名字；空向量的归属标签 | 名字由 `NativePorts.statementName` 给出；空向量用 `IExpandPorts.emptyLabel` 的专用标签 | 不再借用 `newGroup__`、`bindGroup__` 的 `Id` |
| 端口语句改为 CSyntax 的专门构造 | 不改 | 要在老语法和 Classic 共用的十几个上游模块（`CSyntax`、`CFreeVars`、`CSubst`、`CVPrint`、`ParseOp`、`CtxRed`、`IConvLet`、`GenBin` 等）中加分支；这些形式只存在于解析到 TCheck 之间，送给展开器的 `connectGroups__` 仍按位置传参 |
| 端口路径的多种表示 | 不合并 | 静态路径只有 `LayoutStep` 一个来源，显示（`stepsPath`）、编码名（`encodePortPath`）和引脚名（`flattenUSId`）都由它推出；`PortPaths.PortStep` 是可含运行时下标和切片的 `assign` 左值路径，`pvpString` 打印的是用户的原文，与静态路径是不同的概念；`GenWrap.portPath` 是唯一的反向解析，只用于老语法包装路径上引脚重名的报错 |
| 端口编号的负数暗号 | 改为命名常量 `unregisteredPort__`（-1）、`absentPort__`（-2），展开器用 `IExpandPorts.registeredPort` 判断 | 没有改成带标签的类型：展开器收到的仍是整数，而每次端口操作都要多一次匹配 |
| IType 层的端口结构识别（`portReference`、`emptyPortVector`） | 保留；端口类型名改为共用 `NativePorts.portTypes` | 它在展开的高频路径上，CType 版的 `portNode` 要经 `iToCT` 转换，而 `iToCT` 只能处理具体类型；端口接口本来就共用 `isPortInterface` |
| `IExpand` 中端口原语分支的样板代码 | 不改 | 重复的只是取位置和名字的两行参数解码；编码已集中在 `evalPosition`、`evalString`，抽辅助函数要改 22 个分支，只省十来行 |
| Prelude 中成对的方向变体 | 不合并 | 8 对中 5 对语义不同（读取、端点、登记、本地端口、端口值的表示），另 3 对各一两行，只差字段或构造函数；输入和输出分用两种类型，类型检查才能拦住方向错误；编译器一侧的选择已集中在 `portFunction` |
| 读取用的死代码：`NativePorts.Access` 的 `Reading`、Prelude `portBitMask__`/`portIndexMask__` 的 `writing` 参数和读取分支、原语 `primPortSliceMask` 及其展开（`IExpandPorts.sliceMask`、`PortRange.sliceWidth`） | 删除 | 读端口走 `readInput__` 等，从不经过计算驱动范围的函数。`Prim.PrimPortSliceMask` 构造器保留：`.bo`、`.ba` 按 `PrimOp` 在类型中的位置编码原语，删掉它会改变其后原语的编码，留到下次更新格式号时一并删除 |

## 2. 基本端口

### 2.1 模块头与接口生成

- [`CVParser`](../../src/comp/Parser/BSV/CVParser.lhs) 的 `pNativePortType`、`pPortGroup` 解析类型简写和同组声明。`pImperativeReg` 处理新旧模块体里的 `reg`。根接口生成和导出见[模块头与字段](#131-模块头与字段)。
- [`NativePorts`](../../src/comp/NativePorts.hs) 检查自动接口与本包及非限定导入类型的重名。[`nativeModuleBody`](../../src/comp/Parser/BSV/CVParserPorts.lhs) 给内部线和寄存器选用未占用的实例名，所以端口 `r` 和用户实例 `r_reg` 可共存。
- [`PortBoundary`](../../src/comp/PortBoundary.hs) 和 [`GenWrap`](../../src/comp/GenWrap.hs) 共用 [`checkPinNames`](../../src/comp/PortLayout.hs) 检查端口重名。按扁平名称查重，冲突时报 T0161，指出双方原始路径。

### 2.2 模块体展开

`assign` 在解析时就与普通变量更新分开，[`lowerBlock`](../../src/comp/Parser/BSV/CVParserPorts.lhs) 把它们留在原位置，这样[循环](#142-变量更新和端口驱动)不会把实例当作迭代变量。普通输出由 `newPortSink__` 创建，`portDrive__` 更新，读取得到最终值，见[读取得到最终值](#151-读取得到最终值)。组合接口的输出叶子由 `localOutput__` 创建，它同样调用 `newPortSink__`，只是包装成输出端口。端口列表中声明的端口在模块返回接口时登记（`bindInput__`、`bindOutput__`），组合接口的叶子在分配时登记（`localInput__`、`localOutput__`）。两者都通过 `inputWithId__`、`outputWithId__` 构造端口值，端口值的表示只写在这两处。

新模块的根接口由编译器构造。手写根方法、返回接口值或手写端口的实现时，按声明位置诊断。

**内部名。** 输入端口由旁路线 `x_w` 实现，`output reg` 由寄存器 `cnt_reg` 实现。[`CVParserPorts`](../../src/comp/Parser/BSV/CVParserPorts.lhs) 给这两个实例名加 Id 属性 `IdPPortStorage`，记下端口名。展开时实例名由 [`IStateLoc`](../../src/comp/IStateLoc.hs) 重新生成，属性留在实例路径的 `isl_inst_id` 上，`stateLocPortStorage` 从中取回端口名。两处起名都把对这些实例的读取写成端口名：展开期为位选择起的名字（[`inferName`](../../src/comp/IExpandUtils.hs)，`__h` 编号），以及 [`AConv`](../../src/comp/AConv.hs) 经 [`SignalNaming`](../../src/comp/SignalNaming.hs) 为表达式起的名字（`___d` 编号）。只改起名，实例名不变。写 Verilog 时，[`AVerilog.bindOutputRegs`](../../src/comp/AVerilog.hs) 把已与端口合并的寄存器实例改用端口名，写入值和写使能因此是 `cnt$D_IN`、`cnt$EN`，与模块内声明的寄存器相同。`.ba` 和 Bluesim 中的实例名仍是 `cnt_reg`。属性随原生模块本体写入 `.bo`，随实例写入 `.ba`。

标识符中可以写 `$`。Verilog 后端在两处检查完整信号名，冲突时直接报 G0150。先由 [`AState`](../../src/comp/AState.hs) 检查实际引脚名与输出寄存器存储实例的信号名，涵盖 [`ARenameIO`](../../src/comp/ARenameIO.hs) 改名前后的名字，如 `cnt_reg$EN`。随后 `bindOutputRegs` 在替换写入信号前，检查 `cnt$D_IN` 和 `cnt$EN` 是否与已有引脚、参数、实例或其他信号重名。两次检查都在 `-remove-dollar` 处理之前。

### 2.3 实例端口

[驱动表](#153-驱动表和综合边界)按实际端口编号索引。`let p = u;` 后，先写 `u.a[3:0]` 再写 `p.a[5:2]`，G0129 指出交集 `[3:2]` 和两处赋值位置。若 `p` 指向同一具体化的另一个实例，这两次写入互不冲突。跨实例的 G0032 通过 `RPNativeConnection` 追溯源码连线。

### 2.4 类型参数和值参数

- 泛型基本端口自动补 `Bits` 约束。对[省略的类型实参](#141-值引用和类型实参)，编译器保留实例与形参的对应关系，在 [`tiDefns`](../../src/comp/TypeCheck.hs) 默认化前检查自由变量。只在模块体中使用的类型参数也能报出实例和形参名。新语法模块的模块体需要、而模块类型中没有的约束，由类型检查记下并加入模块类型。[`inferNatives`](../../src/comp/TypeCheck.hs) 按原生模块之间的引用求强连通分量，先查子模块：某个模块记下约束后，立即加入它的类型并更新符号表（`updateSignature`），再查引用它的模块，所以任意层数只需一遍类型检查。互相递归的一组反复检查，直到不再记下新约束；约束加不进去或反复出现时（每组最多 8 次），改为不推断地检查一次，按 T0030 报错。其他定义仍各自独立检查，看到的是补全后的类型。[`bsc`](../../src/comp/bsc.hs) 用返回的新类型改写包定义并重建一次符号表，供后续阶段使用。加入前，[`readableTyVars`](../../src/comp/TypeCheck.hs) 把类型检查生成的类型变量按种类改名为 `n1`、`t1`、`s1` 等，跳过定义中出现过的名字，使 `.bo`、Bluetcl 和后续诊断中不出现 `_tctyvar` 这类内部名。
- `mkBuffer(c2, 4, r2)` 按位置接收 `Clock`、`Integer`、`Reset`，只有 `depth=4` 进入 key。显式时钟和复位可与 `clocked_by`、`reset_by` 同用。混合容器的静态检查见[实参分类](#171-哪些实例会独立生成)。
- [`checkedLetSeq`](../../src/comp/TCheck.hs) 在类型检查后剔除未使用的纯模块别名，例如 `let spare = mkOld;`，避免未确定的 `IsModule` 类型变量进入 [`rmFreeTypeVars`](../../src/comp/TypeCheck.hs)。实际的模块绑定和副作用仍保留。

### 2.5 端口之间的 `<>`

`<>` 连接两个基本端口（[syntax.md §5.5](syntax.md#55-基本端口的连线)）时复用整组连线的叶子连接，不另设展开操作。

- **操作数是端口引用。** [`TCheck`](../../src/comp/TCheck.hs) 的 `connectGroups` 分支用 `asIfc` 检查两个操作数，与 `assign` 的左值相同，基本端口不被当作读取。否则 `u.a` 会变成数据值，展开时只能报"不是组合接口"。
- **本模块的基本端口没有端口对象。** 模块体中，输入只是旁路线的值，输出只是一个驱动表项（`privateId`）。[`CVParserPorts`](../../src/comp/Parser/BSV/CVParserPorts.lhs) 的 `endpoint` 在 `<>` 处把它们换成端点：输出用 [`sinkOutput__`](../../src/Libraries/Base1/Prelude.bs) 包装已有的驱动表项；输入用 `inputSource__` 登记一个本地输入（`primPortLocalInput`），它只提供值，不能被驱动。`connectCall` 仍按源码中的写法记录两端的路径和归属，报错显示 `a`、`y` 这样的名字。`output reg` 在这里报 P0226。
- **两端都是基本端口。** [`PortLayout.layout`](../../src/comp/PortLayout.hs) 把它们识别为 `Basic` 叶子。`typeRelation` 对两个数据类型相同的叶子，方向相同时视为同一类型，相反时视为互为翻转，再由 `requiredRelation` 按归属判断，规则与组合接口相同。[`PortTypes.groupEquations`](../../src/comp/PortTypes.hs) 令两端的数据类型相等，泛型实例的类型实参可以由连线推断。
- **报错。** `connectionExpr` 对基本端口给出专门的消息：数据类型不同、两端都提供值、两端都被驱动，以及一端不是端口（`shape`，提示改用 `assign`），都报 T0162。
- **对调与扇出。** 两端的先后不影响结果：`connectLeaf` 按端口记录而不是按书写顺序判断来源。一个来源连多个目标时，每条 `<>` 为本模块输入各登记一次来源（`inputSource__`），或各自读取同一个实例输出，目标各有自己的驱动表项。
- **连线。** 之后与整组连线的叶子相同：`connectLeaf__` 由 [`IExpandPorts.connectLeaf`](../../src/comp/IExpandPorts.hs) 按端口记录判断来源和目标，再写入驱动表，因此重复驱动（G0129）、条件端口不存在（G0143）和动态下标的处理都与 `assign` 一致，生成的 RTL 也相同。

### 2.6 诊断速查

| 编号 | 检查点 |
|---|---|
| P0225、T0159 | 端口和模块的声明错误；端口和接口的类型错误。原有解析和类型错误仍可能先报出 |
| P0226 | 端口驱动的写法错误，包括用 `=` 或 `<=` 写端口 |
| P0227、P0228 | 条件端口、模块别名的声明错误 |
| P0229、P0230 | [`pImportExportList`](../../src/comp/Parser/BSV/CVParser.lhs) 检查包的导入、导出跨行或同行多条 |
| T0161 | 不同端口展开成同一个 Verilog 名（[`checkPinNames`](../../src/comp/PortLayout.hs)） |
| T0162 | 端口连线（`<>`，含两个基本端口）和整组操作（`groupExpr`、`connectionExpr` 和 [`IExpandPorts`](../../src/comp/IExpandPorts.hs) 的方向检查） |
| T0163 | 推不出实例的类型实参 |
| T0160 | Classic 包使用原生模块：[`tiStmtBind`](../../src/comp/TCheck.hs) 在绑定的类型含原生接口时报告，写端口时也报告。按语句所在文件判断 Classic，因为一次 `-u` 编译可能同时处理 BSV 和 Classic 包，全局的语法模式只反映第一个包 |
| G0129 | 重复驱动 |
| G0130 | 展开期使用端口值时，所用的位尚未驱动 |
| G0131 | 缺失驱动，告警并补零。`?` 计作驱动 |
| G0132 | 运行时条件控制驱动或选择驱动目标，或切片写入边界在展开期未确定。允许动态下标驱动 |
| G0133 | 端口驱动带隐式条件 |
| G0134 | 实例输出未读，默认关闭，用 `-warn-unread-instance-output` 开启 |
| G0135 | 应为静态常量的实参依赖运行时值 |
| G0150 | Verilog 后端发现 `output reg` 的内部信号与其他声明重名 |
| G0032 | 调度前发现组合环，包括同一模块内端口之间的环，保留旧错误编号 |

## 3. 组合接口

### 3.1 组合接口的类型与方向

[`pBasicPortPrototype`](../../src/comp/Parser/BSV/CVParser.lhs) 解析手写接口中的 `input`、`output`，复用基本端口类型简写和字段表示。接口里的 `output reg` 报 P0225。读入导入包后，[`portShape`](../../src/comp/PortTypes.hs) 递归查看字段声明及类型实参。端口类型的各处遍历都用 [`portNode`](../../src/comp/PortTypes.hs) 识别一层结构：基本端口、`Vector`、`Flipped`、接口或其他类型。各处再按自己的用途处理：`portShape` 分类，`needsPortCheck` 判断方法结果是否要复查，`nativeFieldKind` 取字段种类，`portContext` 补约束，`layout` 展开成叶子，TCheck 判断 `assign` 的目标能否整组连接。

| 分类 | 当前处理 |
|---|---|
| `Composite` | 基本端口和组合子接口。声明为模块端口时由编译器实现 |
| `Legacy` | 方法、老子接口或空接口。不能作为原生模块的端口，`interface T f` 的 `T` 是这类接口时报 T0159 |
| `Deferred` | 有待确定的类型参数或关联类型。保留操作，实参确定后复查 |
| `MixedRoot` | 自动生成的模块根含混合字段，只在端口类型已报 T0159 时出现。手写混合接口报 T0159 |

[`addCompositeTypes`](../../src/comp/PortDecls.hs) 为可翻转接口生成内部 `$Flipped` 对偶类型，遇到重名再加编号。两个声明各带指向对方的 `PIComposite`，并定义双向的 [`Flip__`](../../src/Libraries/Base1/Prelude.bs) 实例。`Flipped` 是关联类型函数。每个基本字段交换方向，子接口递归翻转，[`Vector.bs`](../../src/Libraries/Base1/Vector.bs) 中 `Vector` 的 `Flip__` 实例保持长度。名字、顺序、类型参数和对偶关系随 `.bo` 传递。`Flipped#(t)` 的 `t` 不是原生端口接口时（如 `Reg#(Bit#(8))`、函数类型或 `Bit#(8)`），找不到 `Flip__` 实例；[`ContextErrors`](../../src/comp/ContextErrors.hs) 把两个方向的谓词合成一条 T0031，按类型说明 `Flipped` 需要原生端口接口，不出现内部类名。

[`StreamIO.bsv`](../../src/Libraries/Base1/StreamIO.bsv) 用普通组合接口和翻转别名实现[流接口](syntax.md#44-组合接口)，沿用上表的类型分类。

### 3.2 端口赋值、变量改绑和整组连线

`=` 只更新局部接口变量及其向量元素，沿用 BSV 变量更新。`assign` 的左边是组合端口及其元素时，产生单向连接。`<>` 直接产生双向的 `connectGroups__` 操作，普通 `mkConnection` 按原规则查找。

| 源码 | 等价的逐字段意图 |
|---|---|
| `si <> u.si;` | `assign u.si.x = si.x; assign u.si.valid = si.valid; assign si.ready = u.si.ready;` |
| `si <> so;` | `assign so.x = si.x; assign so.valid = si.valid; assign si.ready = so.ready;` |
| `u.so <> v.si;` | `assign v.si.x = u.so.x; assign v.si.valid = u.so.valid; assign u.so.ready = v.si.ready;` |
| `assign u.d = src;` | 对仅有 `input x` 的单向接口，驱动 `assign u.d.x = src.x;` |
| `let p = u.d; p = src;` | 只改绑 `p`，没有驱动 `u.d.x` |

**本模块与实例要求同类型，同侧要求互为翻转类型。** [`connectionExpr`](../../src/comp/PortLayout.hs) 比较名义类型、实参、向量长度、路径和叶子类型。归属明确时预查方向。`assign` 发现反向字段时提示使用 `<>`。归属不明时，逐个叶子根据实际端口引用检查。

**整组推断。** [`TCheck`](../../src/comp/TCheck.hs) 在检查[实例类型实参](syntax.md#61-实例化)前，依据 [`groupEquations`](../../src/comp/PortTypes.hs) 统一名义类型的参数。整组 `assign` 与 `<>` 均可推断元素类型、数值参数和向量长度。只知道一端的类型时需要归属信息才能选用同型或对偶型。信息不足时要求明确类型，展开时仍复查名义类型、方向和实际目标。

**端口归属。** 展开器根据[实际端口引用](syntax.md#54-整组连线)确定方向。元组保留创建时的引用，后续改绑只更新对应变量。检查空向量时，依靠创建来源和元素类型判断方向。动态选择的逐字段处理见[整组连接示例](#16-组合接口与整组连接)。

### 3.3 老语法方法返回值

[`portShape`](../../src/comp/PortTypes.hs) 在接口声明和具体类型上都检查方法返回值。`fieldResult` 取出 `ActionValue` 的载荷，`checkMethod` 递归检查向量、翻转类型及嵌套接口。已知返回组合接口时报 T0159。普通数据方法和直接转发已有自动根接口沿用原有行为。

方法自身的类型参数可能晚于接收者确定。[`checkMethodCall`](../../src/comp/TCheck.hs) 在选择字段、应用实参后按当前类型替换复查，即使结果未使用也会检查。经泛型函数转发、到展开时才确定具体类型的调用，在 [`IExpand`](../../src/comp/IExpand.hs) 复用同一个 `legacyMethod` 检查。

### 3.4 具体类型、展开与综合

1. [`portContext`](../../src/comp/PortResolve.hs) 为泛型数据叶子及未定的翻转类型补 `Bits`、`Flip__` 约束。对需要复查的旧模块结果插入 `legacyResult__`。[`legacyProvider`](../../src/comp/PortTypes.hs) 检查嵌套模块及变为具体类型的泛型结果，逐元素检查 `ModuleContext` 返回的元组。旧包装可转发自动生成的根接口，手工提供组合子接口报 T0159。
2. [`PrimPortGroup`](../../src/comp/IExpand.hs) 在类型规约后调用 [`groupExpr`](../../src/comp/PortLayout.hs)，按声明顺序和下标构造 `Basic`、`Bundle`、`Array`。`Allocate` 分配本地输入线和输出记录，`Finish` 取得最终值，`Register` 登记实例字段，`Expose` 标记外部端口。Prelude 以枚举 `PortGroupOp__` 传递这些操作，编译器按构造器序号解码为 `GroupOp`。只含无参构造器的类型在展开器中表示为标签值（`PrimChr`），[`evalConNo`](../../src/comp/IExpand.hs) 两种形式都接受。
3. `PrimPortConnect` 在两端类型确定后生成逐字段操作。两端的归属由解析器写成枚举 `PortSide__` 的构造器（[`sideCon`](../../src/comp/NativePorts.hs)），TCheck 用 `sideOfCon` 识别，展开时按构造器序号解码为 `PortSide`。之后再交给 `evalCExpr` 做类型检查和展开。`PrimPortConnectLeaf` 要求每对字段恰有一侧能驱动，按实际编号展开候选目标，整组和显式部分赋值共享驱动记录。
4. [方案 C](#172-原生端口直接综合方案-c) 将同一布局用于子模块综合和父模块实例化。`ci[0].x` 的引脚名为 `ci_0_x`，在父模块中可见的实例信号如 `u$ci_0_x`。

## 4. 条件端口

### 4.1 解析与接口类型

- [`pPortItem`](../../src/comp/Parser/BSV/CVParser.lhs) 把端口列表中的 `if`/`else` 和 `begin … end` 解析为树。`flattenPorts` 为每个 `if` 编号，给每处声明记录从外到内的分支路径。预处理后源码位置相同的两个 `if` 也有不同的编号。路径上各层条件的合取决定这处声明何时生效。生成的接口类型包含全部端口，其余与[基本端口](#2-基本端口)相同。
- 同名同类型的端口合并，条件取各分支条件的析取。
- 同名不同类型的端口：
  - `typedPort` 先按 P0225 排除无条件重名和同一分支内的重复声明，再逐对检查类型不同的声明。沿两条路径从外到内比较，须在同一编号的 `if` 上分别进入真、假分支。若先遇到不同编号，或一条路径是另一条的前缀，便在后一处声明报 P0227，并指出前一处的位置。检查只看分支结构，不推断条件表达式是否互补。
  - `PortTree` 和 `PortBranch` 只在解析时使用。直接导入已有的 `.bo` 时无法重新检查原始分支结构，见[升级步骤](syntax.md#111-升级步骤)。
  - 要求条件只引用类型参数。解析器把条件换算成类型级比较（由 `TMax`、`TMin`、`TSub` 组合），端口类型写成 Prelude 中 `TIf#(条件, 类型1, 类型2)` 的嵌套，父模块在类型检查时得到具体类型。`TIf` 是 Prelude 中 `TIf__` 类的关联类型函数，条件为 1 或 0 时分别取两个类型。模块类型带上相应的 `TIf__` 约束。
  - 模块体中，条件相同的静态 `if` 分支里的名字改写为编译器内部名，如 `d$0`。内部名绑定到端口经类型转换原语得到的值。该原语在展开时不做任何事，且只在条件为真的分支中使用，此时两侧类型相同。`output reg` 的内部名逐个方法转换。规则中的名字按规则内外的 `if` 改写，规则动作由改写后的语句重新生成。
- 声明错误报 P0227，包括：条件引用端口、同名不同类型的条件含值参数或不支持的运算、同名端口方向不一致。同一分支重复声明同名端口按一般的重复声明报 P0225。`condType` 只换算比较、`!`、`&&`、`||`、`valueOf`、非负整数字面量和 `True`/`False`。

### 4.2 端口有无的求值

- 模块体先用 `portCondition__` 求出各条件，不是展开期常量时报 G0135。条件端口在静态 `if` 中创建。不存在的端口不分配连线：内部句柄绑定为缺失标记（端口号 -2，即 `absentPort__`），对外字段为缺失端口值。
- 生成模块时，`IExpand` 用 `PortBoundary` 中每个引脚的存在性测试（`pinPresent`）检查模块的接口值，只为存在的端口生成引脚。
- 生成之后，`bsc` 按实际引脚重建实例侧的边界。父模块实例化时，不存在的端口绑定为缺失标记，不连接。
- Prelude 的端口操作遇到缺失标记时：驱动、读取、观察和只有一端缺失的整组连接报 G0143；注册、导出和两端都缺失的整组连接跳过。
- Bluetcl 的 `module ports` 和 `submodule ports` 只列实际引脚，`type full` 列出全部端口。

### 4.3 时钟、复位为空

- `prepareInstance` 求值 `Clock`、`Reset` 实参。为空时：
  - 在 key 中加入 `参数名=noClock` 或 `参数名=noReset`；
  - 把该参数从模块的时钟、复位参数中去掉；
  - 在模块体中代入 `noClock`、`noReset`。
- 顶层和别名不经过这一步：顶层的时钟、复位视为不为空，别名不能提供时钟、复位。

### 4.4 诊断与文件

| 编号 | 检查点 |
|---|---|
| P0227 | 条件分支中的声明错误 |
| G0135 | 端口条件不是展开期常量 |
| G0143 | 使用在这组实参下不存在的端口 |

- 条件在解析时编入模块体，接口类型与[基本端口](#2-基本端口)相同。`.bo` 只增加新的端口原语，原语编号追加在末尾。

## 5. 独立生成

### 5.1 综合根、入口和实参

- 原生模块上的 `(* synthesize *)` 被忽略并报 G0136。`-g` 选择带类型形参或带 `Clock`/`Reset` 以外值形参的原生根报 G0137。入口与私有本体及模块别名见[实参分类](#171-哪些实例会独立生成)。带这些形参的模块可改为用 `-g` 选择它的别名。
- [`bsc.hs`](../../src/comp/bsc.hs) 在 `DFwriteBin` 阶段生成导出签名，并按[模块头与字段](#131-模块头与字段)的规则补入生成的接口。子模块的 `genPackageName` 绑定到定义包。
- [`adaptModuleMonad`](../../src/comp/IExpandParams.hs) 处理 `ModuleContext`。替换 `IsModule` 字典后，只有其余参数类型和结果接口都不变，才把基础模块的实例化请求提升到调用者的上下文。否则在原上下文内联。

### 5.2 展开与诊断

编译器在 [`compilePackage`](../../src/comp/bsc.hs) 中为每个包创建一份 `Plan`，同一 key 在其中只展开一次。先处理包内的老语法综合模块，再按 `-g` 的顺序处理原生根。各根的展开路径独立，已完成的具体化可以复用。加 `-continue-after-errors` 时，`compilePackage` 的 `rootChecked` 像老语法综合模块一样捕获单个原生根的错误并继续，只为成功的根写清单；`Plan` 的 `failed` 记下报过错的 key，另一个根再遇到时直接失败，不重复报告。每次展开通过 [`handleScope`](../../src/comp/Error.hs) 记录打开的文件，[`runG`](../../src/comp/IExpandUtils.hs) 退出时只关闭本次打开且尚未关闭的文件，父模块的句柄仍可使用。展开期间的诊断上下文用完整 key 和实例化位置表示模块。

| 诊断 | 触发点 |
|---|---|
| G0136 | 原生模块标注了 `(* synthesize *)`。[`CVParser`](../../src/comp/Parser/BSV/CVParser.lhs) 解析时告警并忽略该属性 |
| G0137 | `-g` 指定的原生模块带有 `Clock`、`Reset` 以外的参数，[`compilePackage`](../../src/comp/bsc.hs) 在展开前报告，提示用模块别名固定实参 |
| G0138 | 同一展开路径再次出现相同 key。内联层不切断路径 |
| G0139 | 深度超过 `-specialization-max-depth`，默认 64。根深度为 0，内联层不增加深度 |
| G0140 | 同一份 `Plan` 中某个模块定义的不同 key 数首次超过 `-specialization-warn-limit`，默认 64，设为 0 关闭 |
| G0141 | 最终名与本次设计中的另一个模块相同，包括老语法综合模块、BVI 和外部函数模块、`-remove-dollar` 转换后的名字和 `setModuleName` 指定的名字 |
| G0145 | 实例化了原生模块、且单独综合（带 `(* synthesize *)` 或用 `-g` 指定）的老语法模块又被另一个模块实例化；不单独综合的老语法模块内联到使用者中，不检查。[`recordModule`](../../src/comp/SpecPlan.hs) 按子模块的 Verilog 名检查。本包的这类综合根由 `forParent` 登记，导入包的从 `.bo` 的 `PPNativeChildren` 读取 |
| G0146 | `setModuleName` 用法错误：名字已确定（调用过 `genModuleName` 或已执行过一次），值不是展开期常量 `String`，不是普通 Verilog 标识符，或是 Verilog 关键字 |
| G0147 | `setModuleName` 所在的模块不是具体化：无参数模块、综合根、模块别名、内联模块或老语法模块。老语法模块在解析时告警，其余在展开时告警 |
| G0148 | 同一 key 在本次设计中选到了不同的类型类实例来源，见[类型类实例来源](#53-具体化身份与命名) |
| G0149 | 加了 `no_default_clock` 的原生模块，默认时钟没有引脚，但有东西需要它：在默认时钟域、模块信息中带时钟引脚的实例（寄存器含 `output reg` 的存储、带 `CLK` 的子模块），或调用系统任务的规则。[`checkPinlessClock`](../../src/comp/bsc.hs) 在两种后端分开之前检查，Bluesim 与 Verilog 的结论一致 |

### 5.3 具体化身份与命名

**用完整 key 区分具体化，名字由 key 算出。** [`SpecKey`](../../src/comp/SpecKey.hs) 保留 `specOwner` 和 `fullKey`。包名限定定义，实参按声明顺序用 UTF-8 编码。整型用带符号的十进制值，布尔值用 `True` 或 `False`，实数用可往返的十六进制浮点字面量。字符串按 BSV 规则加引号和转义，内含 `|`、`=` 或换行也只占一行。构造写构造名：无载荷的构造求值后只剩标签，[`constructorName`](../../src/comp/IExpandParams.hs) 按类型的构造表把标签还原为名字，如 `mode=Fast`、`m=Invalid`；带载荷的写成 `m=Valid(3)`。向量按下标、结构体按字段声明顺序递归编码。类型实参先归一化再限定类型名。

**定名。** [`SpecPlan.generate`](../../src/comp/SpecPlan.hs) 遇到新 key 时不立即登记名字，而是建立一份定名状态，经 [`NativeService`](../../src/comp/IExpandUtils.hs) 的 `nsModuleName`、`nsSetModuleName` 交给展开器。以下情况先到者定名：

- 执行到 `(* setModuleName = e *)`。解析器把属性转为 `setModuleName__` 语句，带上属性所在的原生模块名。[`IExpand`](../../src/comp/IExpand.hs) 的 `PrimSetModuleName` 求值字符串，只有正在生成的具体化就是属性所在的模块时才交给 `nsSetModuleName`，否则告警 G0147；
- 调用 `genModuleName`；
- 模块体结束。[`compileModule`](../../src/comp/bsc.hs) 在调度前取得最终名，改写 `IModule` 的模块名。

默认名由 [`SpecKey.defaultName`](../../src/comp/SpecKey.hs) 算出：无参数模块、别名和根用模块名；具体化用不含包名的模块名加 `_` 和 16 位十六进制哈希，再按 `-remove-dollar` 改写 `$`。哈希先对 `fullKey` 的 UTF-8 字节做 FNV-1a 64 位，再做 MurmurHash3 的末端混合 `fmix64`。单用 FNV-1a 时，只差最后几个字节的 key 得到几乎相同的值；`fmix64` 让每一位都随输入变化。下面的 Python 与编译器的结果相同，可从 `// key:` 行算出文件名：

```python
def suffix(key):
    h = 0xcbf29ce484222325
    for b in key.encode():
        h = ((h ^ b) * 0x100000001b3) & 0xffffffffffffffff
    for m in (0xff51afd7ed558ccd, 0xc4ceb9fe1a85ec53):
        h = ((h ^ (h >> 33)) * m) & 0xffffffffffffffff
    return f"{h ^ (h >> 33):016x}"
```

默认名不依赖计数或遍历顺序。默认名和指定名都经 [`SpecNames.claim`](../../src/comp/SpecNames.hs) 登记，由 `reserve` 查重，冲突报 G0141。老语法综合根的名字在建立 `Plan` 时登记，BVI 和外部函数模块在 [`checkInstances`](../../src/comp/SpecPlan.hs)、`recordModule` 中登记。G0140 按包含包名的 `specOwner` 分别统计具体化数量。输出目录中已有的文件不参与。

**类型类实例来源。** [`unheapDictionary`](../../src/comp/IExpandUtils.hs) 保留实参选择的字典，[`dictionaryOrigin`](../../src/comp/IExpandParams.hs) 记录实现包、类型类和参与选择的输入类型。来源不进入 key，但同一设计中同一 key 的来源必须相同：`Weight#(Word)` 来自两个不同实现包时不能共用定义，报 G0148。

### 5.4 生成文件与增量编译

| 文件 | 编译器写入的信息 |
|---|---|
| [`.bo`](../../src/comp/GenBin.hs) | 包的编译结果。实例化了原生模块的老语法综合根带属性 `PPNativeChildren` |
| `.v` | 原生模块在版本和时间说明之后加一行 `// key: <完整 key>`，只供阅读；端口注释由 [`AVerilog`](../../src/comp/AVerilog.hs) 按方向写作 `// input x`、`// output y`。老语法模块与上游相同 |
| [`.vlist`](../../src/comp/SpecPlan.hs) | 每个综合根一份，按子模块优先的顺序列出本次编译生成的、该根用到的模块 |
| [`.ba`](../../src/comp/GenABin.hs) | 保存原接口、调度、路径和实例，供 Bluesim、Bluetcl 和读回工具使用。`abmi_identity` 记录模块的定义 |

**确定依赖。** [`recordModule`](../../src/comp/SpecPlan.hs) 从 [`moduleChildren`](../../src/comp/ABinUtil.hs) 取得后端实例和 `aNoInline` 引入的函数模块，为写清单记下本次生成的模块及其子模块名。`AConv` 保留函数标识上的生成标记，可据此排除 Classic 外部函数，后者与 BVI 模块一样登记为外部模块名。另一次编译生成的模块，即导入包中的老语法综合模块和 `noinline` 函数模块，在本次记录中没有条目，清单不列出它们。

**写出。** 每个模块生成后即写出 RTL 和 `.ba`，过滤器在写出 RTL 后执行，与上游相同。[`writeFileCatch`、`writeBinaryFileCatch`](../../src/comp/FileIOUtil.hs) 先写入同一目录下的临时文件，成功后再改名为目标文件（`withTemporary`）；写入、关闭或改名失败时原文件保持不变，读者也不会看到写了一半的文件。老语法的输出同样如此。原生模块的 Verilog 兼容改写用 [`aVeriQuirksStable`](../../src/comp/AVeriQuirks.hs)：先按名字的拼写给定义排序，再给 `__q` 临时信号编号，不受标识符驻留顺序影响，同一 key 从源码或从导入的 `.bo` 生成的 RTL 相同。老语法模块仍用 `aVeriQuirks`。不可去掉：没有它时，`__q` 的编号跟随本进程中字符串的登记顺序，即之前读过哪些文件。实测上游的老语法模块，`bsc -verilog L.bsv` 与 `bsc -u -verilog U.bsv`（同一进程中先编译 `L.bsv`）生成的 `mkL.v` 中 `__q1`、`__q2` 对调。老语法模块的 RTL 一般只在编译它所在的包时生成一次，很少遇到；原生模块的同一个 key 会由多个综合根、从源码或 `.bo`、在 `-u` 联编中反复生成，没有它，文件内容就取决于谁最后编译。等价性检查能证明这些版本电路相同，但不能让构建可重现。编译成功后写 `.bo`，再由 [`writeManifests`](../../src/comp/SpecPlan.hs) 写各综合根的 `.vlist`。不检查已有文件，同名文件直接覆盖。开启 `-continue-after-errors` 时，失败后也写出带错误标记的 `.bo`，供导入时报告 G0088。

**增量编译。** `-u` 与上游相同：[`chkUpd`](../../src/comp/Depend.hs) 按依赖顺序比较源码、`` `include `` 文件、依赖包和各综合根输出文件的修改时间，另检查 `.bo` 格式。生成选项不记录，改变后须不带 `-u` 重编。

**链接。** [`mergeVerilog`](../../src/comp/SpecFiles.hs) 把 `.vlist` 展开为文件列表，相对路径以清单所在目录为准，同一文件只保留一次。Bluesim 链接与上游相同。

## 6. 编译流程与增量重编

### 6.1 一次完整编译

1. **命令行与依赖。** [`bsc`](../../src/comp/bsc.hs) 解析选项。带 `-u` 时，[`Depend`](../../src/comp/Depend.hs) 读取各包的 `import`，按依赖顺序逐包判断是否要重编（见[增量重编的策略](#62-增量重编的策略)）。不带 `-u` 时只编译命令行给出的包，导入包须已有 `.bo`。
2. **解析与类型检查。** 每个要编译的包进入 [`compilePackage`](../../src/comp/bsc.hs)：
   - 解析模块头和端口声明，直接转换模块体；
   - 读入导入包 `.bo` 中的签名，补对偶类型，检查组合接口的类型，解析运算符，建立符号表；
   - `GenWrap` 生成老语法综合模块的包装，`TCheck` 做类型检查，拆分 `assign` 左值并插入端口读取；
   - `IConv` 转为内部语法，登记原生模块的实例化入口和私有本体。各步骤的细节见[编译流程和数据寿命](#12-编译流程和数据寿命)。
3. **建立 `Plan`。** 登记老语法综合根的名字，从导入包的 `.bo` 读取带 `PPNativeChildren` 的老语法模块。
4. **生成。** 先依次编译包内的老语法综合模块，再处理原生综合根。父模块展开到原生实例时：
   - [`IExpandParams`](../../src/comp/IExpandParams.hs) 求出并冻结实参，得到完整 key；
   - [`SpecPlan.generate`](../../src/comp/SpecPlan.hs) 检查环和深度。key 已完成则直接复用，否则构建；
   - [`compileModule`](../../src/comp/bsc.hs) 展开模块体（含端口驱动、读取和最终值替换），按[定名规则](#53-具体化身份与命名)取得最终名，内联，再由 `finishModule` 转换、调度、分析路径，生成并写出 RTL 和 `.ba`；
   - 记录依赖，把 `VModInfo` 和端口布局返回父模块，父模块继续展开。
5. **写包和清单。** 编译成功时写 `.bo`，再写各综合根的 `.vlist`。
6. **链接（`bsc -e`）。** Verilog：[`mergeVerilog`](../../src/comp/SpecFiles.hs) 展开 `.vlist`，去重后交给仿真器。Bluesim：与上游相同，读取 `.ba` 层次，生成 C++ 并链接。

### 6.2 增量重编的策略

只在包一级判断：`-u` 按源码、`` `include `` 文件、依赖包和各综合根输出文件的修改时间，以及 `.bo` 格式决定是否重编一个包，与上游相同。一个包重编时，它生成的全部模块都重新展开、调度和生成，覆盖原文件，不跨编译复用单个模块。

| 改动 | 结果 |
|---|---|
| 只改顶层包 | 只重编顶层包，它用到的具体化全部重新生成，包括其他包定义的 |
| 改某个库包 | 该包及导入它的包重编 |
| 改生成选项（如 `-remove-dollar`、`-specialization-max-depth`、`-verilog-filter`）或 `-D` 宏 | `-u` 察觉不到，须不带 `-u` 重编 |
| 删除某个综合根的 `.v` | `-u` 重编定义它的包 |

## 7. 中间文件与持久化数据

| 文件 | 位置 | 粒度 | 写入时机 | 读取者 |
|---|---|---|---|---|
| `<包>.bo` | `-bdir`，未设时在源码目录 | 每个包 | 包编译成功后，在 RTL 和 `.ba` 之后 | 导入它的包、`-u`、Bluetcl |
| `<模块>.ba` | `-bdir` | 每个生成的模块（Bluesim 或 `-elab`） | 该模块生成后 | Bluesim 链接、Bluetcl、`dumpba` |
| `<模块>.v` | `-vdir` | 每个生成的模块（Verilog） | 该模块生成后 | 仿真和综合工具、`bsc -e`、`-u` |
| `<综合根>.vlist` | 综合根 `.v` 所在目录 | 每个综合根（Verilog） | 编译成功后，在 `.bo` 之后 | 用户的仿真和综合流程、`bsc -e` |

每次生成都重写这些文件。格式号见[当前文件头](#81-当前文件头)。

### 7.1 `.bo`

文件头之后依次编码：包名和直接依赖表（每个依赖带其 `.bo` 的内容哈希）、用户可见的签名、全部定义的签名、属性（含原生模块模板 `PPNativeModule`、别名 `PPNativeAlias`，以及实例化了原生模块的老语法综合根 `PPNativeChildren`）、定义（含原生模块的实例化入口和私有本体），以及按键的编码字节排序的关联类型缓存。整个文件的哈希就是这个包的内容哈希，导入者的依赖表用它。`.bo` 不记录生成的文件。

### 7.2 `.ba`

保存 `ABin`，有三种：普通模块 `ABinMod`、外部函数 `ABinForeignFunc`，以及调度失败时供 Bluetcl 诊断的 `ABinModSchedErr`。`ABinModInfo` 的字段：

| 字段 | 内容 |
|---|---|
| `abmi_path`、`abmi_src_name` | 源文件位置和定义它的包 |
| `abmi_identity` | 本模块的定义：`Legacy "包::模块"` 或 `Native key 实例来源`。Bluetcl 据此区分原生模块 |
| `abmi_apkg` | 调度后的 `APackage`：模块名、实例（含子模块的 `VModInfo`）、规则、方法和端口 |
| `abmi_aschedinfo`、`abmi_method_dump` | 调度结果和方法冲突信息 |
| `abmi_pps`、`abmi_oqt` | 模块属性和原始接口类型 |
| `abmi_pathinfo` | 组合路径 |
| `abmi_flags` | 编译该模块时的选项 |
| `abmi_vprogram` | 可选，生成的 Verilog 程序 |

### 7.3 `.v`

依次为：BSC 生成的版本和时间说明（可用 `-no-show-version`、`-no-show-timestamps` 去掉）；原生模块在此加一行 `// key: <完整 key>`，只供阅读，编译器不读取；方法冲突、端口和路径说明；正文。老语法模块与上游相同。过滤器在写出后执行。

### 7.4 `.vlist`

每行一个相对于清单所在目录的 RTL 路径，子模块在前，去掉重复项。只列本次编译生成的模块，不列原语、外部 RTL，以及另一次编译生成的老语法综合模块和 `noinline` 函数模块。

### 7.5 内存中的对应结构

| 结构 | 用途 |
|---|---|
| [`Definition`](../../src/comp/SpecArtifact.hs) | 定义身份：`Legacy "包::模块"` 或 `Native key 实例来源`。用于重名诊断和 `.ba` |
| [`Artifact`](../../src/comp/SpecArtifact.hs) | 本次生成的一个模块：名字、身份、`.v` 路径和生成的子模块名。用于写清单 |
| [`Registry`](../../src/comp/SpecNames.hs) | 本次编译已占用的名字及其定义 |
| `Completed`（[`SpecPlan`](../../src/comp/SpecPlan.hs)） | 已完成的具体化：身份、父模块的实例化方式、子树高度及通向最深叶子的实例。只在一次编译中存在 |

## 8. 包文件与展开文件格式

### 8.1 当前文件头

| 文件 | 格式号 | 需要保存的数据 |
|---|---|---|
| [`.bo` 包文件](../../src/comp/GenBin.hs) | `bsc-bo-20261220-2` | 依次编码包名与依赖表、两份 `CSignature` 及 `IPackage` 其余字段 |
| [`.ba` 展开文件](../../src/comp/GenABin.hs) | `bsc-ba-20261220-2` | `ABinModInfo` 用 `abmi_identity` 记录模块的定义，另保存版本、展开结果、连线来源、端口声明和选项 |

**格式独立维护。** 为[内部名](#22-模块体展开)新增 Id 属性 `IdPPortStorage` 后，`.bo`、`.ba` 的格式号更新为 `20261220-2`。第 2 批的简化给 `.bo` 的模块属性新增 `PPNativeChildren`，`.ba` 去掉 `abmi_requires`，保存的选项少了 `-specialization-name-hashed`，两者格式号都已更新。此前，`.bo` 删除了单独的源码摘要和产物索引，保留结构体的 [`deriving(Bits)` 标记](#131-模块头与字段)，新增别名记录 `PPNativeAlias`；第 1 批删除 4 个读取检查原语并新增 `PrimPortFinal`，原语按枚举序号编码，`.bo`、`.ba` 的格式号随之更新。`.ba` 复用原有的原始接口类型、类型类实例来源和输出寄存器标记。端口编号、驱动表和求值堆仅在展开期间使用。格式号独立于 `bsc -v`，修改文件头不能转换旧数据。

**如何处理旧格式。** [`checkPackage`](../../src/comp/Depend.hs) 在 `-u` 复用前检查每个包，包括没有综合根或未选后端的包。对于只有二进制文件的中间包，[`binImports`](../../src/comp/GenBin.hs) 只解码包名和依赖表，补齐传递依赖，不重复解码整个定义树。依赖包格式过期且有源码时，按依赖顺序重编，并把更新状态传给导入者。无源码时报告 S0005。

**保持顺序稳定。** 纯二进制包之间只检查格式，不增加源码排序约束。同一源码包经多条路径导入时，只访问一次，保留每条重编依赖。读回时先解码接口签名，再解码定义，避免改变标识符首次登记的顺序。[`GenBin`](../../src/comp/GenBin.hs) 写入关联类型缓存（`ipkg_atf_cache`）时按键的编码字节排序，避免内部编号变化导致内容相同的包产生不同的依赖哈希。[`SolvedBinds`](../../src/comp/SolvedBinds.hs) 把互不依赖的字典绑定按依赖深度和名字排序，不让任何绑定排到它依赖的绑定之前，原因相同：`-u` 先解析其他包时，求解器遇到字典的先后会变。

`-u` 不读取 `.ba`。格式不兼容的 `.ba` 在 Bluesim 链接或 Bluetcl 加载时报 S0005，重新生成即可。编译器、标准库、Bluetcl 和读回工具要使用兼容格式，升级步骤见[语法与需求](syntax.md#111-升级步骤)。

## 9. 相对起点的修改

**起点**：上游 `d0ecddfd` 依次应用 `../pr/` 下的补丁 1–4，即分支 `autoifc` 中的 `3c68682b`。四个补丁与新语法无关：更新 b1197 的接口转储期望；`.bo` 字节确定（`GenBin`、`SolvedBinds`）；`-u` 检查编译读到的每个 `.bo`（`Depend`、`GenBin`、`BinData`）；修复 `bit_blast`（`AVerilog`）。**最新代码**：`autoifc` 的 v0.3.0，本节的统计即 `3c68682b` 到它的差异。v0.1 的全部修改即 `../pr/5-native-ports.patch`；本仓库没有单独的 v0.1 提交，从 v0.1.1（`c703e6d3`）开始。

**规模**：`src/` 下 79 个文件，新增 19 个（3,099 行），修改 60 个（增 3,592 行，删 720 行）。另有测试、`util/` 下的 Bluetcl 脚本和本目录的三份文档。

### 9.1 新增的源文件

| 文件 | 行数 | 作用 |
|---|---:|---|
| [`NativePorts.hs`](../../src/comp/NativePorts.hs) | 275 | 端口字段和端口操作的共用构造：Prelude 端口函数的调用和按端口种类选择函数的表（`portFunction`）、端口语句的名字（`statementName`）、根接口字段的登记（`registerFields`）、驱动（`drivePort`）、端口归属 `PortSide` 与 `PortSide__` 构造器的对应 |
| [`PortTypes.hs`](../../src/comp/PortTypes.hs) | 299 | 端口类型的结构识别（`portNode`）和分类（`portShape`），方法结果、老语法提供者的检查，`Flipped` 的接收者类型，连线两端的类型等式（`groupEquations`） |
| [`PortResolve.hs`](../../src/comp/PortResolve.hs) | 77 | 读入导入签名后，补组合接口的对偶类型和数据叶子需要的约束 |
| [`PortDecls.hs`](../../src/comp/PortDecls.hs) | 71 | 生成组合接口的翻转对偶类型（`addCompositeTypes`） |
| [`PortLayout.hs`](../../src/comp/PortLayout.hs) | 252 | 具体接口的布局树（`Layout`）及其遍历（`foldLayout`）、整组操作（`groupExpr`）、`<>` 连线（`connectionExpr`，组合接口和基本端口）、引脚重名检查 |
| [`PortBoundary.hs`](../../src/comp/PortBoundary.hs) | 109 | 原生综合根的引脚，以及两端的投影和构造（方案 C） |
| [`PortPaths.hs`](../../src/comp/PortPaths.hs) | 38 | 把端口访问拆成根表达式和字段、下标、切片 |
| [`PortRange.hs`](../../src/comp/PortRange.hs) | 115 | 动态下标的候选范围和字段的打包位范围 |
| [`IExpandPorts.hs`](../../src/comp/IExpandPorts.hs) | 417 | 展开期的端口身份、覆盖范围和持续驱动，整组连线的方向检查 |
| [`IExpandFinal.hs`](../../src/comp/IExpandFinal.hs) | 153 | 模块体展开结束后，把读到的占位值换成最终驱动值，检查组合环 |
| [`IExpandParams.hs`](../../src/comp/IExpandParams.hs) | 241 | 实例化时求值并检查实参，返回交给求值器的模块表达式 |
| [`CVParserPorts.lhs`](../../src/comp/Parser/BSV/CVParserPorts.lhs) | 432 | 原生模块体的转换：端口存储、`assign` 和 `<>` 的降级（含本模块基本端口的 `<>` 端点）、条件端口 |
| [`SpecPlan.hs`](../../src/comp/SpecPlan.hs) | 250 | 单根串行生成：每个 key 生成一次，检查深度和循环，定名 |
| [`SpecKey.hs`](../../src/comp/SpecKey.hs) | 91 | 具体化的完整 key 和默认名的哈希 |
| [`SpecNames.hs`](../../src/comp/SpecNames.hs) | 59 | 本次编译生成的模块名，每个名字属于一个定义 |
| [`SpecWrap.hs`](../../src/comp/SpecWrap.hs) | 99 | 模块的综合边界：老语法模块的包装或原生模块的端口，不必展开模块体 |
| [`SpecArtifact.hs`](../../src/comp/SpecArtifact.hs) | 55 | 本次编译生成的模块及其子模块，用于写各综合根的清单 |
| [`SpecFiles.hs`](../../src/comp/SpecFiles.hs) | 52 | 生成文件的名字和清单的内容 |
| [`StreamIO.bsv`](../../src/Libraries/Base1/StreamIO.bsv) | 14 | 库中的组合接口 `StreamIn`、`StreamOut` |

### 9.2 修改的源文件

| 阶段 | 文件（增/删） | 修改 |
|---|---|---|
| 解析 | [`CVParser.lhs`](../../src/comp/Parser/BSV/CVParser.lhs)（+673/−70） | 原生模块头、端口声明和类型简写、两组参数、`assign`、`<>`、`reg`、条件端口、模块别名、组合接口定义、`#(...)` 类型实参，新语法的识别，`import`、`export` 行尾可省的 `;` |
|  | [`CVParserCommon.lhs`](../../src/comp/Parser/BSV/CVParserCommon.lhs)（+55/−7） | 解析状态中的端口表、`PendingBody`、`PortHeader`、`ParsedPackage`，语句 `ISAssign` |
|  | [`CVParserImperative.lhs`](../../src/comp/Parser/BSV/CVParserImperative.lhs)（+28/−16）、[`CVParserAssertion.lhs`](../../src/comp/Parser/BSV/CVParserAssertion.lhs)（+7/−2）、[`CVParserUtil.lhs`](../../src/comp/Parser/BSV/CVParserUtil.lhs)（+1） | `assign` 留在不能驱动端口的位置时报 P0226，内部名不参与未赋值检查，`ISAssign` 和 `ISRule` 新字段的处理 |
|  | [`ParseOp.hs`](../../src/comp/ParseOp.hs)（+38/−16） | 读入导入声明后再解析运算符表达式，在这里首次核对显式类型实参 |
|  | [`Parser/BSV.hs`](../../src/comp/Parser/BSV.hs)（+1/−1）、[`Lex.hs`](../../src/comp/Lex.hs)（+2/−2） | 导出 `bsvParseSource`；词法项派生 `Show` |
|  | [`Pragma.hs`](../../src/comp/Pragma.hs)（+32）、[`PragmaCheck.hs`](../../src/comp/PragmaCheck.hs)（+16/−1）、[`CVPrint.hs`](../../src/comp/CVPrint.hs)（+1） | 新属性 `PPNativeModule`、`PPNativeAlias`、`PPNativeChildren`、`PPOutputRegs`、`RPNativeConnection`、`PINativeIfc`、`PIComposite`；原生综合边界同样按扁平字段名检查方法属性 |
|  | [`CSyntaxUtil.hs`](../../src/comp/CSyntaxUtil.hs)（+6） | `cToVector` |
| 类型检查 | [`TCheck.hs`](../../src/comp/TCheck.hs)（+251/−21） | `assign` 和 `connectGroups` 的类型推断（两端按端口引用检查），端口读取的去糖，写端口的检查，Classic 包使用原生模块（T0160） |
|  | [`TCMisc.hs`](../../src/comp/TCMisc.hs)（+54/−35） | 约束合并 `joinCtxs` 一次分组后合并各组全部重复谓词，不再每轮只合并一对；与新语法无关，老语法和 Classic 同样受益，见[报告的编译性能](report.md#23-编译性能)。剩余谓词保持输入顺序，同组内较早的谓词并入较晚的那个 |
|  | [`TypeCheck.hs`](../../src/comp/TypeCheck.hs)（+119/−18）、[`TIMonad.hs`](../../src/comp/TIMonad.hs)（+81/−8） | 原生模块按引用关系一遍补约束（`inferNatives`）；记录实例与类型形参的对应，推不出时报 T0163 |
|  | [`ContextErrors.hs`](../../src/comp/ContextErrors.hs)（+28/−4） | `Flipped` 用于非组合接口时只报一条 T0031；原生模块的约束补到模块类型上 |
|  | [`GenSign.hs`](../../src/comp/GenSign.hs)（+5/−3） | 只有 `deriving(Bits)` 的结构体在签名中带 `Bits`，表示按声明顺序打包 |
|  | [`Id.hs`](../../src/comp/Id.hs)（+13）、[`Error.hs`](../../src/comp/Error.hs)（+119/−1） | Id 属性 `IdPPortStorage`；新诊断的消息 |
| 展开 | [`IExpand.hs`](../../src/comp/IExpand.hs)（+526/−128） | 端口原语的展开、原生实例化和具体化请求，读取枚举的构造器序号（`evalConNo`）；`no_default_clock` 的原生模块建立没有引脚的默认时钟 |
|  | [`IExpandUtils.hs`](../../src/comp/IExpandUtils.hs)（+203/−32） | `NativeRequest`、`NativeService`，展开状态中的端口表，时钟和复位参数的端口名（`nativeArgName`），没有引脚的默认时钟（`makePinlessClk`） |
|  | [`IConv.hs`](../../src/comp/IConv.hs)（+44/−4） | 原生模块的公开入口和私有模块体，模块别名 |
|  | [`IStateLoc.hs`](../../src/comp/IStateLoc.hs)（+8）、[`Prim.hs`](../../src/comp/Prim.hs)（+78） | 实现端口的实例对应的端口名；端口原语 `PrimPort*` |
|  | [`ISyntax.hs`](../../src/comp/ISyntax.hs)（+2/−1）、[`ISimplify.hs`](../../src/comp/ISimplify.hs)（+2/−2）、[`FixupDefs.hs`](../../src/comp/FixupDefs.hs)（+1/−1） | 注释包内不保存自身的哈希；化简时保留 `IPackage` 的其余字段；导出 `fixUp` |
| 后端 | [`AVerilog.hs`](../../src/comp/AVerilog.hs)（+76/−25） | `output reg` 端口（寄存器实例在 Verilog 中改用端口名，写入信号为 `o$D_IN`、`o$EN`）、端口注释、原生端口的分组；`bit_blast` 的修复来自补丁 4，这里只加 `output reg` 的分支 |
|  | [`InlineReg.hs`](../../src/comp/InlineReg.hs)（+35/−33）、[`BackendNamingConventions.hs`](../../src/comp/BackendNamingConventions.hs)（+13/−2）、[`Verilog.hs`](../../src/comp/Verilog.hs)（+7） | `output reg` 直接作为端口更新；`VAOutputReg` |
|  | [`AConv.hs`](../../src/comp/AConv.hs)（+5/−4）、[`SignalNaming.hs`](../../src/comp/SignalNaming.hs)（+5） | 读端口生成的信号以端口名命名 |
|  | [`APaths.hs`](../../src/comp/APaths.hs)（+26/−10）、[`GraphWrapper.hs`](../../src/comp/GraphWrapper.hs)（+21/−1） | 组合环报 G0032 时按端口路径和驱动来源说明；求紧急度和输入到输出的路径时只搜索能到达目标的节点（`findReachablesTo`），结果不变，长组合链上不再随链长二次增长，见[报告的编译性能](report.md#23-编译性能) |
|  | [`ASyntax.hs`](../../src/comp/ASyntax.hs)（+7/−1）、[`SimExpand.hs`](../../src/comp/SimExpand.hs)（+19/−2） | 没有引脚的默认时钟：`getAPackageInputs` 不把它算作 Verilog 输入；Bluesim 展平层次时按时钟名找到实例的这个时钟（`pinlessClockWires`），作顶层时照常为它生成时钟。[`IExpandUtils.hs`](../../src/comp/IExpandUtils.hs) 的 `adjustInhigh` 跳过它 |
|  | [`AVeriQuirks.hs`](../../src/comp/AVeriQuirks.hs)（+10/−1）、[`ASyntaxUtil.hs`](../../src/comp/ASyntaxUtil.hs)（+13/−21） | `aVeriQuirksStable` 按名字拼写给定义排序后再编号临时信号；`tsortADefsBy` |
| 文件与主流程 | [`bsc.hs`](../../src/comp/bsc.hs)（+273/−74） | 原生根的选择和串行生成，调用一遍补约束，写 `.bo` 和清单；没有引脚的默认时钟的检查（`checkPinlessClock`，G0149） |
|  | [`GenWrap.hs`](../../src/comp/GenWrap.hs)（+75/−41） | 保留原生模块模板，等具体类型确定后再处理；老语法综合根转发原生实例的根接口时暴露其端口（`ExposeFn`）；包装与原生综合根共用引脚重名检查 |
|  | [`Depend.hs`](../../src/comp/Depend.hs)（+19/−16） | 解析结果 `ParsedPackage`，按 `-remove-dollar` 求输出文件名 |
|  | [`GenBin.hs`](../../src/comp/GenBin.hs)（+11/−10）、[`BinData.hs`](../../src/comp/BinData.hs)（+29） | `encodeBinFile` 取代 `genBinFile`，记录结构体的 `deriving(Bits)`，格式号 `bsc-bo-20261220-2`；新属性和 `Definition` 的编码 |
|  | [`GenABin.hs`](../../src/comp/GenABin.hs)（+24/−11）、[`ABin.hs`](../../src/comp/ABin.hs)（+4/−1）、[`ABinUtil.hs`](../../src/comp/ABinUtil.hs)（+14/−13） | `.ba` 格式号 `bsc-ba-20261220-2`，`abmi_identity`，`moduleChildren` |
|  | [`FileIOUtil.hs`](../../src/comp/FileIOUtil.hs)（+26/−4） | `withTemporary`：先写临时文件再改名 |
|  | [`TopUtils.hs`](../../src/comp/TopUtils.hs)（+10/−2） | `commentV` 把版本和时间说明与其余注释分开 |
|  | [`Flags.hs`](../../src/comp/Flags.hs)（+4/−1）、[`FlagsDecode.hs`](../../src/comp/FlagsDecode.hs)（+25） | 选项 `-specialization-max-depth`、`-specialization-warn-limit`、`-warn-unread-instance-output`；`.vlist` 作为 Verilog 文件列表 |
| Bluetcl | [`bluetcl.hs`](../../src/comp/bluetcl.hs)（+61/−41）、[`TypeAnalysis.hs`](../../src/comp/TypeAnalysis.hs)（+5/−5）、[`TypeAnalysisTclUtil.hs`](../../src/comp/TypeAnalysisTclUtil.hs)（+29/−27） | 原生实例的类型和端口查询，`type full` 的 `input`、`output` 成员；只在打包顺序确定时给出字段的位偏移 |
| 库 | [`Prelude.bs`](../../src/Libraries/Base1/Prelude.bs)（+345/−1） | 端口类型、端口原语和端口函数（含 `<>` 用的 `sinkOutput__`、`inputSource__`），`Flip__`/`Flipped`、`TIf__`，`PortGroupOp__`、`PortSide__`，端口的 `WrapField` 实例 |
|  | [`Vector.bs`](../../src/Libraries/Base1/Vector.bs)（+2）、[`depends.mk`](../../src/Libraries/Base1/depends.mk)（+1） | `Vector` 的 `Flip__` 实例；`StreamIO` 的依赖 |
| 构建 | [`update-build-version.sh`](../../src/comp/update-build-version.sh)（+1）、[`vendor/yices/v2.6/.gitignore`](../../src/vendor/yices/v2.6/.gitignore)（+3） | 与新语法无关：前者只在末尾多一个空行；后者忽略 `yices2` 目录，从导出的源码构建时 Yices 源码放在这里（[报告 A.2](report.md#a2-从新的仓库构建)） |

### 9.3 测试、脚本和文档

| 范围 | 修改 |
|---|---|
| [`testsuite/bsc.autoifc/`](./) | 新增，177 个文件：`native`、`specialization`、`composite`、`connect`、`interface`、`clocks`、`conditional`、`params`、`header`、`body`、`names` 等用例，以及本目录的三份文档 |
| [`testsuite/bsc.bluetcl/targeted/port_types/`](../bsc.bluetcl/targeted/port_types/) | 新增 5 个文件、修改 `port_types.exp`：原生端口和条件端口的 Bluetcl 查询 |
| [`testsuite/bsc.bluetcl/packages/expandPorts/`](../bsc.bluetcl/packages/expandPorts/) | 13 个期望随 `expandPorts` 的位序更新：位段按 `pack` 的位序对应 |
| `testsuite/bsc.options/` | 13 个期望：帮助和选项列表多了 3 个新选项 |
| `testsuite/bsc.interra/preprocessorTestcases/define/` | 1 个期望：解析错误提示的候选 token 多了 `#` |
| `testsuite/bsc.bluetcl/packages/makedepend/` | 1 个用例：`SYNTAXERROR` 原来靠 `import` 行缺 `;` 制造语法错误，现在行尾可省，改为同一行接着写第二条 `import`；`Foo.bsv` 和期望 `error1.bluetcl-out.expected` 随之更新 |
| `bsc.typechecker/numeric`（3 个）、`bsc.interra/messages/EContextReduction`、`EContextReductionVar`、`bsc.interra/bugs/bugID263`、`bsc.bugs/bluespec_inc/b1720` | 7 个期望：约束合并改变后，类型错误中缺少的约束列出的先后、生成的类型变量名和可交换参数的写法不同；错误码、位置和条数不变 |
| `testsuite/config/unix.exp`、`cleanonly.mk`、`.gitignore` | 计算具体化默认名的 `spec_name`；`make clean` 删除 `*.vlist`；忽略 `__pycache__` 和 `*.got.vh` |
| [`util/bluetcl-scripts/`](../../util/bluetcl-scripts/) | `portUtil.tcl`（+191/−506）、`expandPorts.tcl`（+4/−6）：位序按 `pack`，默认展开模块自己的接口，保留自定义 `Bits` 的整体编码 |
| [syntax.md](syntax.md)、本文件、[report.md](report.md) | 新增 |
