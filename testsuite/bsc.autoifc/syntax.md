# 原生端口语法与需求

| 主题 | 语法 | 编译器实现 | 验证 |
|---|---|---|---|
| 基本端口、寄存器和模块参数 | [§4.1–§4.3](#4-模块头与端口)、[§5.1–§5.3](#5-模块体)、[§6](#6-实例化与连线) | [基本端口](impl.md#2-基本端口) | [基本端口](report.md#12-基本端口) |
| 组合接口、翻转和流传输 | [§4.4](#44-组合接口)、[§5.4](#54-整组连线) | [组合接口](impl.md#3-组合接口) | [组合接口](report.md#13-组合接口) |
| 条件端口 | [§4.5](#45-条件端口) | [条件端口](impl.md#4-条件端口) | [条件端口](report.md#14-条件端口) |
| 按实参独立生成、命名和增量编译 | [§8](#8-独立生成) | [独立生成](impl.md#5-独立生成) | [独立生成](report.md#15-独立生成) |

[前端架构](impl.md#1-bsc-原生端口前端实现架构) · [语法摘要](#3-语法摘要) · [验证报告](report.md) · [当前回归](report.md#11-当前回归) · [运行环境](report.md#附录a-运行环境) · [使用限制](#10-使用限制) · [兼容性与迁移](#11-兼容性与迁移) · [待定](#12-待定) · [设计决策](#13-设计决策)

> [原生端口直接综合](impl.md#172-原生端口直接综合方案-c)、[命名和增量编译](#8-独立生成)的验证结果见[报告](report.md#1-验证清单)。

**术语**：本文的新语法即 **AutoIFC 语法**，指在模块端口列表中声明基本端口和组合接口的语法（§4、§5），包括条件端口（§4.5）。老语法指 BSV 原有的接口、方法和模块写法。**具体化**（specialization）指按一组实参生成一个独立的模块，见 [§8](#8-独立生成)。

## 1. 修改原则

- 符合 HDL 语言使用习惯/合理性, 保留和发扬函数式编程的长处
- 最小修改原则, 但权衡收益
- 老语法兼容性, 但可以牺牲不常用/不好用/会被替代的语法

## 2. 目标

### 2.1 基本端口

- 新增模块头: 在端口列表里直接声明输入端口、输出端口和子接口
- 编译器按模块头在包顶层生成模块的 interface, 不用手写`interface ... endinterface`: 每个基本端口成为根接口的一个端口字段, 保留声明的名称、类型和方向, 每个子接口成为根接口的子接口
- 基本端口直接支持连续赋值和读取, 具体规则见 §5.2、§5.3; 端口之间可以用 `<>` 连线, 见 §5.5
- `input` 由外部驱动、模块读取，`output` 由模块驱动、外部读取。基本端口默认沿用声明名，命名规则见 §4.3。
- **生成的 RTL 名字友好。** 端口、`output reg`、用户声明的寄存器和实例在 RTL 中沿用声明名；读取端口生成的内部信号以端口名命名，不出现实现端口用的线网和寄存器名。表达式的中间信号沿用 BSC 的命名规则（`__h`、`___d`、`__q` 编号，过长截为 `_ETC`），与老语法相同。规则见 §5.1。
- 省略类型、位宽简写 `#(n)` 和模块体内的 `reg` 声明由解析器展开。`output reg` 的存储和 Verilog 输出规则见 §5.1。
- 组合接口见 §4.4、§5.4; 带参数模块的综合与具体化见 §8
- 新语法只用于 BSV。Classic（`.bs`）没有原生模块的语法：不能声明原生模块；Classic 包实例化原生模块或写其端口时报 T0160，需要时由 BSV 实例化。BSV 代码经 Classic 编写的库（如 `Vector::replicateM`、`Connectable::mkConnection`）使用原生模块不受影响。

### 2.2 组合接口

- 新增组合接口: 由基本端口(和嵌套的组合接口)组成的接口类型, 没有老语法`method`
- 库里提供两种组合接口: `StreamIn` / `StreamOut`
- 新语法模块的端口列表只能写基本端口和组合接口。老语法接口不能作为子接口写在端口列表中（见[待定](#12-待定)），也不能与组合接口互相嵌套。老代码里老语法接口的用法不变

### 2.3 条件端口

- 端口列表中可以用 `if`/`else` 按模块参数选择端口。条件为假的端口在这组实参下不存在，生成的模块没有它的引脚。
- 同名端口可以在互斥的 `if` / `else` 分支中按类型参数取不同类型，父模块直接使用同一个名字。
- 类型检查仍在展开前进行。生成的接口类型包含所有分支的端口，端口是否存在在展开时按实参确定。

### 2.4 独立生成

- 从一个综合根出发，按实参生成可达模块。同一 [key](#82-具体化-key) 共用一份定义，实例各自连线。
- 新语法模块直接综合 `input`、`output` 和组合接口。模块体内部使用 `Reg` 等老语法模块不影响综合方式。
- **具体化的名字只由 key 决定。** 默认名是模块名加 key 的哈希（[§8.3](#83-命名)），与实例化的先后、展开期分支、同时编译的其他综合根和输出目录中已有的文件无关。每次编译都整体重新生成，不复用上次的结果。

### 2.5 适用场景

与 SpinalHDL 等硬件生成器的用法相同：

- 每次编译从综合根出发，整体重新生成它用到的全部模块，覆盖输出目录中的同名文件；不跨编译复用单个模块文件。
- 不同的编译可以共用输出目录。默认名相同即 key 相同，同名文件被后编译的覆盖。以下情况编译器不检查，与上游 BSC 的老语法综合模块共用目录时相同：
  - 两次编译之间源码或生成选项改变，同一 key 生成的内容随之改变，先编译的综合根的清单引用的也是新内容；
  - 不同的编译中，`setModuleName` 给不同的 key 指定了同一个名字；
  - 不同的编译中，两个 key 的哈希相同。同一模块名下累计 1 万个 key 时，概率约为 3×10⁻¹²。
- 编译器不协调不同进程的写入。并发编译时分别设置 `-bdir`、`-vdir` 和仿真输出目录。
- 输出目录归编译器所有，其中的同名文件，包括手写 RTL，都会被覆盖。
- 新语法模块实例化的、单独编译的老语法综合模块按外部模块处理，其 RTL 由用户另行加入文件列表，见 [§8.4](#84-生成检查与增量编译) 的清单规则。含新语法子模块、且单独综合的老语法模块只能作为综合根，见 [§6.1](#61-实例化)。
- 只含老语法模块的编译与上游 BSC 相同。

## 3. 语法摘要

新语法的全部写法如下，详细规定见各节。记法：`[x]` 可省，`{x}` 重复零次或多次，`|` 选一，引号内为原文。

```text
(* 原生模块，§4.1、§4.2；条件端口，§4.5.1 *)
原生模块     = "module" ["#(" 类型参数 {[","] 类型参数} ")"]
                        ["(" 值参数 {[","] 值参数} ")"]
               模块名 "(" 端口项 {[","] 端口项} ")" [provisos] ";"
               {模块体语句}
               "endmodule" [":" 模块名] ;
类型参数     = ("type" | "numeric" ["type"] | "string" ["type"]) 名字 ;
值参数       = 类型 名字 ;
端口项       = 端口声明 | "if" "(" 条件 ")" 分支 ["else" 分支] ;
分支         = 端口项 | "begin" 端口项 {[","] 端口项} "end" ;
端口声明     = "input" [端口类型] 名字 {"," 名字}
             | "output" [端口类型] 名字 {"," 名字}
             | "output" "reg" [端口类型] 名字 ["=" 表达式] {"," 名字 ["=" 表达式]}
             | "interface" 类型 名字 {"," 名字} ;
端口类型     = 类型 | "#(" 类型级数值 ")" ;

(* 模块体中的新语句，§5.1、§5.2、§5.4、§5.5；命名，§8.3 *)
寄存器声明   = "reg" [端口类型] 名字 ["=" 表达式] {"," 名字 ["=" 表达式]} ";" ;
端口驱动     = "assign" 左值 "=" 表达式 ";" ;
端口连线     = 端口 "<>" 端口 ";" ;   (* 两端是组合接口（整组连线）或基本端口 *)
命名属性     = "(*" "setModuleName" "=" 表达式 "*)" ;

(* 实例化，§6.1；模块别名，§8.1 *)
实例化       = ("let" | 接口类型) 实例名 "<-" 模块引用 [类型实参] [实参列表] ";" ;
类型实参     = "#(" 类型 {"," 类型} ")" ;
实参列表     = "(" [值实参 {"," 值实参}] {[","] ("clocked_by" | "reset_by") 表达式} ")" ;
模块别名     = "module" 别名 "=" 模块引用 [类型实参] [实参列表] ";" ;

(* 组合接口定义，§4.4 *)
组合接口     = "interface" 名字 ["#(" 类型参数 {"," 类型参数} ")"] ";"
               字段 {字段}
               "endinterface" [":" 名字] ;
字段         = ("input" | "output") [端口类型] 名字 {"," 名字} ";"
             | "interface" 类型 名字 {"," 名字} ";" ;

(* 包的导入和导出，§4.3。每条语句须写在一行内，每行最多一条导入或导出。 *)
导入         = "import" 包名 "::" "*" {"," 包名 "::" "*"} 结束 ;
导出         = "export" 导出项 {"," 导出项} 结束 ;
导出项       = 名字 | 类型名 ["(..)"] | 包名 "::" "*" ;
结束         = ";" | 行尾 ;   (* 分号也须与关键字在同一行 *)
```

- **识别**：模块头以 `module (`、`module #(numeric`、`module #(type` 或 `module #(string` 开头，或括号内的首个词为 `input`、`output`、`interface`、`inout` 时，按新语法解析，见 [§4.1](#41-模块头)。
- **端口类型**：省略时为 `Bool`；`#(n)` 即 `Bit#(n)`，只用于端口声明、组合接口字段和 `reg`，见 [§4.1](#41-模块头)。
- **分隔**：声明之间的逗号可省，一个声明内部 `a, b` 的逗号不能省，逗号后的名字沿用前一个声明的种类和类型。值参数不能沿用前一个参数的类型。
- **包的导入和导出**　`import`、`export` 不可折行，每行合计最多一条。行尾的 `;` 可省，见 [§4.3](#43-生成的接口类型)。
- **语句位置**：`assign`、`<>` 和 `reg` 只能写在模块级和展开期的 `for`、`if` 中，见 [§5.2](#52-端口驱动)。
- **类型实参**：要么全写，要么全省；值实参必须全部写出，见 [§6.1](#61-实例化)。模块别名的目标有类型参数时须全写，见 [§8.1](#81-综合根与实参)。
- **翻转**：`Flipped#(T)` 可用于端口类型、组合接口字段和类型参数，见 [§4.4](#44-组合接口)。

## 4. 模块头与端口

### 4.1 模块头

```
module [#(类型参数 {[,] 类型参数})] [(值参数 {[,] 值参数})] mkName (端口声明 {[,] 端口声明}) [provisos(...)];
```

- 声明之间的逗号可省(看到`input`/`output`/`interface`就开始新声明), 推荐一行写一个声明、行尾不写逗号; 声明内部`a, b`的逗号不能省, 逗号后的标识符沿用上一个声明的种类和类型(同 Verilog ANSI 风格); 换行不是分隔符

```bsv
module #(numeric w) mkAdd (
    input  Bit#(w)           a, b
    output Bit#(TAdd#(w, 1)) sum
);
```

端口声明以关键字`input`/`output`/`interface`开头:

| 声明 | 含义 | Verilog 对应 |
|---|---|---|
| `input T i1, i2` | 数据输入。顶层由外部驱动，实例由父模块用 `assign` 连线 | `input wire` |
| `output T o1, o2` | 输出端口，模块体中用 `assign o1 = 表达式;` 驱动 | `output wire` |
| `output reg T r [= e]` | 模块内按 `Reg#(T)` 读写。有 `= e` 时复位值为 `e`，省略时按 `mkRegU` 处理 | `output reg` |
| `interface T f1, f2`| 模块提供类型为 `T` 的子接口 `f1`、`f2` | 见 §4.4 |

- 端口类型简写:
  - 省略类型时是`Bool`: `input a`同`input Bool a`(Verilog 里是 1 位端口); 需要`Bit#(1)`时写`#(1)`或`Bit#(1)`
    - 判定: `input`/`output`/`output reg`/`reg`后面是一个标识符, 再下一个 token 是`,`、`)`、`;`、`=`或关键字`input`/`output`/`interface`时, 它是名字(类型取`Bool`); 其它情况按类型解析(如`input t x`、`input Bit#(8) a`、`input #(8) a`)
    - 逗号续写同样适用: `input a, b`两个都是`Bool`
  - `#(n)`等同`Bit#(n)`: `input #(8) a`、`output reg #(w) cnt = 0`; n 是类型级数值(数值字面量、类型参数、`TAdd#(w,1)`等); 现有类型不会以`#`开头, 不冲突
  - 只用于端口声明(端口列表、组合接口字段、`output reg`)和模块体里的`reg`声明(见 §5.1); 普通变量声明、表达式里不支持

- 模块头以 `module (`、`module #(numeric`、`module #(type` 或 `module #(string` 开头时，按新语法解析。若直接写模块名，括号内的首个词为 `input`、`output`、`interface` 或 `inout` 时也按新语法解析。`module mkFoo();` 仍按老语法表示 `Empty` 接口。
- 参数写在模块名之后、括号内是端口列表时，如 `module mkFoo #(Integer n) (input …)`，报 P0225，提示把参数移到模块名之前。
- 新语法至少要有一个端口; `module #(...) mkFoo();`、`module (...) mkFoo();`报错, 没有端口的模块(如 testbench)用老语法`module mkFoo(Empty);`。这样的老语法模块可以实例化新语法模块，单独综合时只能作为综合根，见 [§6.1](#61-实例化)
- 带输入端口的新语法模块不能直接作为 Bluesim 顶层链接，报 G0062，与上游对 `always_enabled` 方法的限制相同。用接口为 `Empty` 的老语法测试平台包一层。只有输出端口的模块可以直接链接。

```bsv
module mkAdd (input #(8) a output #(8) y);
    assign y = a + 1;
endmodule
// bsc -sim -e mkAdd 报 G0062：mkAdd 有输入端口

module mkTb (Empty);         // 老语法测试平台，可以作为 Bluesim 顶层
    Reg#(Bit#(8)) n <- mkReg(0);
    let u <- mkAdd;
    assign u.a = n;
    rule tick; n <= n + 1; endrule
endmodule
```

- 端口列表中写 `inout` 报 P0225，如 `module mkPad (inout #(8) pad);`。双向引脚暂不支持，见[待定](#12-待定)。
- 只能用于包顶层的模块定义; 嵌套在模块或函数里的 module 不能用(生成的接口类型只能定义在顶层)

- **模块端口列表允许基本端口和组合接口混合声明。** 自动生成的模块根接口保留这些字段（§4.3）。

```bsv
module #(type t) module_name (
    interface  StreamIn #(t)  si, up
    interface  StreamOut#(t)  so, down
    interface  Vector#(4, StreamIn #(t))  ci
    interface  Vector#(4, StreamOut#(t))  co
);
```

### 4.2 模块参数

- 模块参数可省略。类型参数写在 `#(...)` 里，值参数写在 `(...)` 里。哪些参数参与具体化见 [§8.2](#82-具体化-key)。
  - 值参数逐项写成 `类型 名字`。
    - 普通数据可以是 `Integer`、`String`、`Real`、`Bool`、`Bit#(n)`、`Int#(n)`、`UInt#(n)` 以及包含这些类型的结构体、元组和向量。值可在展开期计算，如 `for` 的循环变量。普通数据必须求成常量，不生成隐式模块端口。
    - 值参数在类型检查时只知类型、不知值，不能用于决定类型；需要决定位宽或类型的参数写成类型参数。
    - 值参数不能标为 `parameter`，新语法不生成 Verilog `parameter`。
    - 额外的 `Clock`、`Reset` 保留在模块参数列表，按位置传入，见 [§6.1](#61-实例化)。
    - 函数、模块和接口实例（如 `Reg#(t)`、`FIFOF#(t)`）保留引用。混合参数中的普通数据必须逐项在展开期求成常量，包括未使用的字段和元素。
    - 检查失败时指出实例路径、参数名和具体字段或元素下标。例如 `mkBoundary.m.p[1].b` 表示实例 `m` 的参数 `p` 中下标为 1 的元素的 `b` 字段。

      ```bsv
      // mkMix 的参数 S 含 Reg#(Bit#(8)) a 和 Bit#(8) b，r 是寄存器，x 是 input
      let a <- mkMix(S{a:r, b:3});           // 合法
      // let b <- mkMix(S{a:r, b:x});        // 错误，x 非常量
      // let c <- mkMix(S{a:r, b:r._read});  // 错误，寄存器读值非常量
      ```

  - 类型参数写成 `type t`、`numeric n` 或 `string s`，也接受 `numeric type n` 和 `string type s`。可用于指定位宽和元素类型。
    - 实参必须是类型级的值，例如数值字面量、类型、上层模块的类型参数或 `TAdd#(w,1)` 等类型运算。不能使用 `Integer` 变量等值表达式。
    - 模块体内用 `valueOf(w)` 取数值。
- 两组参数分开写，类型参数在前。值参数的类型可以引用类型参数，如 `Vector#(n, Integer) coeffs`。端口列表和模块体都可以引用模块参数。
- 组内逗号可省略。值参数不能沿用前一个参数的类型，`Integer a, b` 要写成 `Integer a, Integer b`。

```bsv
module #(
    numeric w
    type t
) (
    Integer depth
) mkExample (
    input  Bit#(w)          a
    output Bit#(TAdd#(w,1)) sum
    output t                tag
);
```

- 类型参数按声明顺序成为生成模块的接口类型参数, 值参数不进入: `interface MkExampleIfc#(numeric type w, type t)`; 模块的结果类型是 `MkExampleIfc#(w, t)`
- 值参数的类型和端口类型中用到的类型变量须在 `#(...)` 中声明。生成的接口不带 `provisos`。例如 `sz` 只出现在 `provisos(Bits#(t, sz))` 中时，端口位宽可写 `SizeOf#(t)`。
- 模块头可以写 `provisos(...)`。编译器为泛型基本端口和组合接口中的泛型数据字段自动补 `Bits` 约束。模块体中其他用法需要的约束，例如实例化泛型子模块时子模块要求的约束，也由编译器补到模块类型上，不必写在 `provisos` 中。这些约束沿实例化关系逐层向上补，层数不限，一遍类型检查完成。它们在用具体类型实例化该模块时检查，不满足时在实例化处报错。老语法模块仍按原规则手写。

```bsv
module #(type t) mkCarry (input t a output t y);   // 寄存器需要 Bits#(t, n)
    Reg#(t) r <- mkRegU;
    rule step; r <= a; endrule
    assign y = r;
endmodule

module #(type t) mkRelay (input t a output t y);    // 不写 provisos，编译器补上 Bits#(t, n)
    let c <- mkCarry;
    assign c.a = a;
    assign y = c.y;
endmodule

let p <- mkRelay#(Bit#(8));       // 合法
// let q <- mkRelay#(Integer);    // 错误，Integer 没有 Bits 实例，在此处报 T0031
```

### 4.3 生成的接口类型

- 将模块名的首字母大写并追加 `Ifc`, 例如 `mkExample` → `MkExampleIfc`, `fooTop` → `FooTopIfc`
  - 生成的接口名与本包或非限定导入的类型重名时报错，可改模块名解决。
  - 不支持复用已有接口: 端口相同的两个模块生成两个不同的接口类型, 不能互换
- 基本端口字段具有类型和方向, `input T` 为输入端口, `output T` 与 `output reg T` 为输出端口, 读取得到的值类型均为 `T`
- **基本端口直接读取，禁止使用调用语法。** 本模块端口和实例端口都不能加调用括号，即使括号内没有实参。普通变量和老语法方法沿用原有 BSV 规则。

  ```bsv
  // x 是本模块输入端口，y 是普通输出
  assign y = x;    // 合法，直接读取
  let a = (x);     // 合法，括号用于表达式分组
  // assign y = x();      // 错误，空调用
  // assign y = (x)();    // 错误，分组后仍是端口调用
  // let q = y();  // 错误，输出端口也不能调用
  ```

- 基本端口每周期有效, 不生成额外的 `EN`、`RDY` 握手信号

  ```bsv
  let u <- add#(8);  // 见 §6.2，只有 a、b、sum 三个数据端口，无 EN、RDY
  assign u.a = x;
  assign u.b = 1;
  let y = u.sum;
  // let z = u.sum(); // 错误，实例端口不能空调用
  // u.a(x);         // 错误，端口不能作为方法调用
  ```

- **模块声明和实例使用同一套端口布局。** 保留声明顺序、接口层次、方向和数据类型。基本端口按 `Bits` 的编码整体传输，零位宽端口不生成数据引脚。`output reg` 对外仍是输出端口。带条件端口的模块按同一组实参取舍端口，条件为假的端口不生成引脚，见 [§4.5](#45-条件端口)。
  - `input Vector#(2, Bit#(4)) words` 对应一个 8 位输入 `words`。
  - `interface Vector#(2, Link#(Bit#(8))) a` 中的 `a[0].x` 和 `a[1].x` 分别对应 `a_0_x` 和 `a_1_x`。

- Bluetcl 的 `type full` 按方向将基本端口列为 `input` 或 `output`，给出数据类型和端口名。`output reg` 也列为 `output`。老语法方法和子接口仍分别列为 `method` 和 `interface`。`module ports` 和 `module porttypes` 沿用原有格式。遍历 `type full` 的脚本要处理 `input`、`output` 成员。自定义 `Bits` 的结构体保留为整体位向量，不能按字段声明顺序推断打包位置。

  ```tcl
  # input #(8) a 和 output #(8) sum 的成员信息，省略属性
  {input  {Bit#(8) a}}
  {output {Bit#(8) sum}}
  ```

- Bluetcl 在默认设置下也能用 `submodule ports`、`submodule porttypes` 和 `submodule full` 查询实例。`u.si.x` 保留 `si` 子接口和字段 `x`，对应引脚 `si_x` 的类型与子模块定义一致。

- `expandPorts.tcl` 生成的[包装模块](report.md#125-bluetcl-和端口包装)按实际端口的方向、名称、位宽和数据类型展开并连接。基本端口不增加 `EN`、`RDY`，老语法方法保留原有握手信号。
  - 向量按下标从小到大声明，元素 0 接低位。例如 `Vector#(2, Bit#(4)) lanes` 展开的 `lanes_0` 接 `[3:0]`，`lanes_1` 接 `[7:4]`。
  - 结构体使用 `deriving(Bits)` 且字段位宽可核对时按字段展开。自定义或无法确认的结构体编码整体保留。

    ```bsv
    // 结构体有 a、b 两个字段
    input Pair p;  // Pair 使用 deriving(Bits)，展开为 p_a、p_b
    input Swap q;  // Swap 自定义 Bits，保留打包端口 q
    ```

- Verilog 端口名沿用 BSC 现有规则:
  - 基本端口默认使用声明名，如 `a`、`sum`。启用 `-remove-dollar` 后，含 `$` 的 Verilog 标识符按 BSC 规则改名。
  - `Clock`、`Reset` 参数以参数名作为 Verilog 端口名, 如 `c2`、`r2`（老语法为 `CLK_c2`、`RST_N_r2`）。门控时钟的门控端口沿用 BSC 的规则, 如 `CLK_GATE_c2`, 仍受 `gate_prefix` 控制。`clock_prefix`、`reset_prefix` 和 `-reset-prefix` 只改变默认的 `CLK`、`RST_N`。参数名与默认时钟或复位的端口名相同时报 P0183
  - 子接口端口是`子接口名_端口名`, Vector 子接口是`子接口名_下标_端口名`, 如`si_ready`、`ci_0_ready`
  - 拼出来的名字和其它端口重名(如基本端口`si_ready`和子接口端口`si.ready`)时报错, 指出两个端口

- 生成的接口在包的顶层定义。导出新语法模块 `mkXxx` 或它的模块别名时，编译器自动导出 `MkXxxIfc(..)`，包括全部字段。没有导出列表时按 BSV 规则导出本包的全部定义。

```bsv
package Ex;
export mkFoo;                    // 同时导出生成的接口 MkFooIfc(..)
module mkFoo (input #(8) a output #(8) y);
    assign y = a;
endmodule
endpackage

// 另一个包中
import Ex::*;
MkFooIfc u <- mkFoo;             // 可以使用接口类型 MkFooIfc
```

- 门面包按名字转出新语法模块或模块别名时，同样自动转出生成的接口及字段。经过多层门面包，规则不变。可以同时显式写出接口，也可以整包转出。模块和接口仍属于各自的定义包。下例中，若要写限定名，使用 `Ex::mkFoo` 和 `Ex::MkFooIfc`。

```bsv
package Facade;                  // 转出 Ex 中的 mkFoo
import Ex::*;
export mkFoo;                    // 同时转出 Ex 中的 MkFooIfc(..)
endpackage

// 使用者只需导入门面包
import Facade::*;
MkFooIfc u <- mkFoo;
```

- 转出泛型模块 `mkBar` 后，使用者可以写 `let u <- mkBar#(8);` 或 `MkBarIfc#(8) u <- mkBar;`。只转出别名 `mkBar8`（定义为 `module mkBar8 = mkBar#(8);`）时，使用者可以写 `MkBarIfc#(8) u <- mkBar8;`。这不会转出 `mkBar` 本身。老语法模块沿用原有的接口导出规则。

- `package`、`endpackage` 可以省略，此时包名取文件名，与上游 BSV 相同。生成的接口、具体化 key 和 `.bo` 都用这个包名。例如 `Adder.bsv` 中不写 `package`、定义 `module #(numeric w) mkAdd (...)` 时，包名为 `Adder`，`mkAdd#(8)` 的 key 为 `Adder::mkAdd|w=8`；没有导出列表，生成的接口随全部定义导出。文件名须能作包名，宜以大写字母开头。省略 `package` 时也不能写 `endpackage`。

- **包的导入和导出必须在一行内写完，每行最多一条 `import` 或 `export`。** 这条规则适用于所有 BSV 文件。一个关键字后可以用逗号列出多项。
  - 从关键字到最后一项都不能换行。写 `;` 时也要放在同一行。违反时在折行后的第一个符号处报 P0229。
  - 同一行出现第二个 `import` 或 `export` 时，即使前面有 `;`，也在第二个关键字处报 P0230。
  - 行尾、文件末尾可以省略 `;`。同一行后面还有其他语句时要写 `;`。项之间缺少 `,` 时仍报 P0005。`package` 行仍须写 `;`。

  ```bsv
  import Vector::*
  import FIFO::*, GetPut::*;
  export mkTop, Pair(..)

  // import Vector
  //     ::*;                    // P0229，包名和 ::* 不能拆开
  // export Pair(..)
  //     ;                       // P0229，分号不能另起一行
  // import A::*; import B::*;   // P0230，同一行两条导入
  // import A::*; export A::*;   // P0230，导入与导出必须分行
  ```

### 4.4 组合接口

- 语法: 沿用`interface 名字#(参数); ... endinterface`, 字段只能写`input T 名字;`/`output T 名字;`/`interface 类型 名字;`, 不能写`output reg`; 一个声明可以用逗号写多个名字, 如`input Bool a, b`; 字段类型可以用 §4.1 的简写(省略为`Bool`、`#(n)`)
- 方向按提供这个接口的模块来看: `input`由外部驱动、模块读; `output`由模块驱动、外部读

```bsv
interface Link;
    input  #(8) x;    // 提供 Link 的模块读 x，由外部驱动
    output #(8) y;    // 提供 Link 的模块驱动 y，由外部读
endinterface

module mkLink (interface Link l);
    assign l.y = l.x + 1;
endmodule

// 父模块中
let u <- mkLink;
assign u.l.x = 3;     // 驱动实例的 input
let v = u.l.y;        // 读实例的 output
```

- **组合接口只能包含基本端口和组合接口（含 `Vector`、`Flipped`），至少一个字段。** 组合接口可跨包导入和嵌套。
- **手写接口禁止混合嵌套。** 基本端口、组合子接口不能与 `method` 或老语法子接口混用。报错指出冲突的字段和类型。
  - 只由`method`和老语法子接口组成的 interface 仍是老语法接口
  - 通过类型参数间接嵌入(如`Wrap#(StreamIn#(t))`)时, 在模块端口列表的使用处检查

  ```bsv
  interface BadIfc;
      input Bool en;
      interface Put#(Bit#(8)) p;  // 错误，手写接口混合了基本端口和老语法子接口
  endinterface
  ```

- Verilog 端口名同 §4.3, 嵌套用`_`连接, 如`aw_valid`、`ci_0_x`
- `Flipped#(X)`: 把 X 里所有`input`/`output`互换, 嵌套的组合接口和`Vector`逐层翻转, 字段名不变
  - `Flipped#(Flipped#(X))`就是`X`
  - 可以用在模块头、组合接口字段和类型参数里, 如`module #(type ifc) mkSlice (interface ifc up  interface Flipped#(ifc) down);`
- 库中的 [StreamIO](../../src/Libraries/Base1/StreamIO.bsv) 用上述语法定义 `StreamIn` 和 `typedef Flipped#(StreamIn#(t)) StreamOut#(type t);`。

- `StreamIn#(t)` 按声明顺序包含 `output Bool ready`、`input Bool valid` 和 `input t x`。`StreamOut#(t)` 是其翻转类型。
- 同一条流在 `valid && ready` 时传输。暂停时发送端保持 `valid` 和数据，直到接收端就绪。`StreamIO` 只定义字段和方向，握手逻辑由模块实现。
- 组合直通时，`fire = up.valid && down.ready`，`free = !up.valid || down.ready`，`stall = !free`。带寄存器的缓冲级分别判断输入与输出握手。

  ```bsv
  // 一级缓冲。si、so 是 StreamIn、StreamOut 端口，full 记录是否有数据，payload 保存数据
  let free = !full || so.ready;
  assign si.ready = free;
  assign so.valid = full;
  assign so.x = payload;
  rule advance (free);
      full <= si.valid;
      if (si.valid) payload <= si.x;
  endrule
  ```

- 子接口 `interface T f` 的 `T` 必须是组合接口或其 `Vector`、`Flipped`，由编译器自动实现。
  - 写 `interface f = ...;` 报错。整组连线用 `<>`，单向连线也可以用 `assign`。
  - `T` 是老语法接口时报 T0159，见[待定](#12-待定)。
  - 类型参数确定为具体类型后，按实际接口类型检查。
- 老语法模块禁止提供手写组合接口，包括嵌套模块、方法返回值和通过类型参数确定的组合接口。方法直接返回、通过 `ActionValue` 返回或返回组合接口向量，均按具体类型检查。

  ```bsv
  interface D;
      input #(8) x;
  endinterface

  interface Old;
      // method D d;                  // 错误，返回组合接口
      // method ActionValue#(D) pop;   // 错误，动作结果是组合接口
      // method Vector#(2, D) ds;      // 错误，向量元素是组合接口
      method Bit#(8) getX;            // 合法，返回普通数据
  endinterface
  ```

- 允许老语法模块直接转发新语法模块实例自动生成的根接口。此例外只适用于转发已有根接口，不能用 `interface f = ...;` 手写组合子接口。这样的老语法模块实例化了新语法模块，单独综合时只能作为综合根（§6.1）。

  ```bsv
  module mkWrap(MkFlatIfc);
      let u <- mkFlat;
      return u;  // 合法，转发已有根接口
  endmodule
  ```

### 4.5 条件端口

#### 4.5.1 条件分支

```
端口项 = 端口声明 | if (条件) 分支 [else 分支]
分支   = 端口项 | begin 端口项 {[,] 端口项} end
```

- 分支是一个端口项，或 `begin … end` 括起的多个端口项。允许 `else if` 和嵌套。

```bsv
module (Integer n) mkSel (
    if (n > 2)      input #(8) wide
    else if (n > 0) input #(4) narrow     // n 为 1、2 时只有 narrow，n 为 0 时两者都没有
    output #(8) y
);
```

- 分支中可以写 `input`、`output`、`output reg` 和组合接口。
- 条件只能是模块参数的展开期常量表达式，求不出常量时报错。可以使用：
  - 数值类型参数和 `Integer` 参数的比较、判非 0，如 `valueOf(n) > 4`、`lanes != 0`
  - `SizeOf#(t)` 判非 0，如 `valueOf(SizeOf#(t)) != 0`
  - `Bool` 参数，如 `hasEn`
  - 枚举比较，如 `mode == Fast`
  - `Clock`、`Reset` 参数是否为空，如 `c2 != noClock`、`r2 != noReset`

```bsv
module (Integer lanes, Bool hasEn) mkFoo (
    input #(8) a
    if (hasEn)
        input en
    if (lanes != 0) begin
        interface StreamIn#(Bit#(8)) si
        output busy
    end
    output #(8) y
);
```

#### 4.5.2 端口的有无

- 生成的接口类型包含所有分支中的端口（§4.3），类型检查照常进行。
- 条件为假的端口在这组实参下不存在：
  - 生成的模块没有它的引脚。Bluetcl 的 `module ports` 只列实际引脚，`type full` 列出全部端口。
  - 在模块体中读写不存在的端口，或在父模块中驱动、读取、用 `<>` 整组连接它时，展开报错，指出该端口或使用它的语句。
  - 未驱动检查只针对实际存在的端口。引脚重名检查针对所有分支的端口。
- 整组连线时，两端对应字段的有无必须一致。
- 同一父模块可以实例化不同配置，并用静态 `if` 选择要连接的端口。

```bsv
let u <- mkFoo(2, True);
let v <- mkFoo(0, False);
assign u.en = go;     // v 没有 en，写 v.en 会在展开时报错
if (useStream)
    u.si <> src;      // v 没有 si
```

#### 4.5.3 时钟、复位为空

- 直接实例化时，空的 `Clock`、`Reset` 实参（`noClock`、`noReset`）记入 key，如 `P::mkCdc|c2=noClock`，按 §8.3 取默认名。非空时 key 不变。
- 通过[模块别名](#81-综合根与实参)固定空实参时，保留别名和别名自己的 key。两种写法都按空实参求值，生成的模块没有对应的时钟、复位引脚，端口条件也按为空求值。
- 这条规则适用于所有 `Clock`、`Reset` 参数，与端口条件是否引用该参数无关。
- 用 `-g` 直接选择带时钟、复位形参的模块时，形参由外部提供，视为非空。用 `-g` 选择别名时，使用定义别名时给出的实参。

```bsv
module (Clock c2) mkCdc (
    input #(8) d
    if (c2 != noClock)
        output #(8) q2
);

let a <- mkCdc(c3);        // key 为 P::mkCdc，生成 mkCdc，有 c2 和 q2
let b <- mkCdc(noClock);   // key 为 P::mkCdc|c2=noClock，生成 mkCdc_2b0fd7909ef1fe66，没有 c2 和 q2
```

#### 4.5.4 同名端口

- 同一名字出现在多个分支中、类型和方向都相同时，合并为一个端口，任一分支成立时存在。
- 类型不同时：
  - 任意两处同名异型的声明必须分别位于同一个 `if` 的两个分支中。允许 `else if` 和嵌套分支。两个独立的 `if` 即使条件互补（如 `valueOf(n) > 4` 和 `valueOf(n) <= 4`），也在声明时报 P0227，无需实例化模块。同一分支内直接重复声明仍报 P0225。
  - 各分支的条件只能引用类型参数，写法限于：数值类型参数或 `SizeOf` 的 `valueOf`、非负整数字面量、比较（`==`、`!=`、`<`、`<=`、`>`、`>=`）、`!`、`&&`、`||`、`True` 和 `False`。条件中出现值参数时报错，提示只有类型参数条件支持同名不同类型的端口。含其他运算时，如 `valueOf(n) * 2 > 8`，报 P0227 并列出可用的写法。
  - 各分支的方向关键字必须相同。
  - 父模块直接使用 `u.d`，类型随实参确定。
  - 父模块本身是泛型、类型实参仍含类型变量时，`u.d` 的类型在父模块中尚未确定，只能泛型地使用。所需约束由编译器自动补上，见 [§4.2](#42-模块参数)。
  - 模块体中，在条件与端口列表相同的静态 `if` 分支里写 `d`，指该分支的端口。规则中的 `if` 也按此处理。条件须与端口列表中的写法相同。在其他位置写 `d` 报错，包括函数体内的 `if`：函数中的 `if` 不参与选择。
- 某些情况下没有任何分支声明该名字时，端口在这些情况下不存在，按 §4.5.2 处理。

```bsv
module #(numeric n) mkBar (
    if (valueOf(n) > 4) input #(32) d
    else                input d
    output #(8) y
);
    if (valueOf(n) > 4) assign y = truncate(d);   // d 为 Bit#(32)
    else                assign y = d ? 1 : 0;     // d 为 Bool
endmodule

let p <- mkBar#(8);   assign p.d = x;   // d 为 Bit#(32)，引脚 input [31:0] d
let q <- mkBar#(2);   assign q.d = b;   // d 为 Bool，引脚 input d
```

## 5. 模块体

### 5.1 端口、寄存器和名字

| 头部声明 | 模块体中的要求 |
|---|---|
| `input T i` | 用端口名读取，禁止写入。 |
| `output T o` | 用 `assign` 整体或部分驱动。读取规则见 §5.3。 |
| `output reg T r` | 模块内按 `Reg#(T)` 读写 `r`，允许条件写入。模块外读 `u.r` 得到类型为 `T` 的寄存器当前值。非零位宽时，生成的 Verilog 端口声明为 `output reg`，由时序块直接更新，不经 `assign` 转接。时钟和复位见下文。`-no-inline-reg` 不改变输出寄存器的声明与写入方式，见[逐拍对照](report.md#124-输出寄存器的逐拍对照)。 |
| `interface T f` | `f` 是子接口名, `T` 是组合接口类型, 见 §4.4、§5.4 |

- **`output reg` 使用模块的默认时钟和复位。**
  - 有初值时同步复位为初值，复位条件沿用 BSC 的 `BSV_RESET_VALUE`，正复位由 `BSV_POSITIVE_RESET` 控制；没有初值时不复位。
  - 父模块用 `reset_by` 指定实例的复位，如 `mkCount(reset_by r2)` 连接 `.RST_N(r2)`；用 `reset_by noReset` 时，复位端口接无效电平，寄存器不复位。`-reset-prefix` 同时改变默认复位的端口名和复位条件，`Reset` 参数的端口仍用参数名。
  - 模块的其他 `Clock`、`Reset` 参数不影响 `output reg`。需要异步复位或其他时钟、复位域时，用内部寄存器（如 `mkRegA`，或带 `clocked_by`、`reset_by` 的寄存器）驱动普通 `output`，如 `assign y = r;`。

- 模块体里用`reg T r [= e];`声明寄存器, 写法同端口列表里的`output reg`: 有`= e`同`Reg#(T) r <- mkReg(e);`, 没有同`Reg#(T) r <- mkRegU;`
  - 一个声明可以用逗号写多个名字, 各自可带`= e`, 如`reg #(8) a = 0, b;`; 类型可以用 §4.1 的简写, 如`reg flag = False;`
  - 新语法和老语法模块体里都能用, 能写`<-`实例化的地方就能写`reg`(模块级和展开期的`for`/`if`里)
  - `reg`是 SystemVerilog 保留字, 现有 BSV 里不能当标识符, 语句里也没有用到, 不冲突
  - 不采用`Reg#(8) u = 0;`: `Reg#(T) u = e;`在现有 BSV 里是把`u`绑定到接口值(如`Reg#(T) r = regs[i];`), 再让`=`表示实例化会有两种含义; `Reg#(8)`表示`Reg#(Bit#(8))`要改全局的类型语法

```bsv
module #(numeric w) mkCounter (
    input            en, clr          // Bool
    input  #(w)      step             // Bit#(w)
    output reg #(w)  cnt = 0          // Reg#(Bit#(w)), 复位值 0
    output           wrap             // Bool
);
  reg #(w) last;                      // Reg#(Bit#(w)) last <- mkRegU;
  assign wrap = (cnt + step) < cnt;
  rule tick (en);
    last <= cnt;
    cnt  <= clr ? 0 : cnt + step;
  endrule
endmodule
```

- 根接口由编译器生成。
  - 手写根接口的 `method` 或用 `return` 返回根接口值时报错，指出位置，提示普通 `output` 用 `assign` 驱动。
- 模块体直接引用端口名。
  - 两个端口同名、拼出的 Verilog 端口名重名（见 §4.3），或用户实例与 Verilog 端口同名（如 `si_ready`，G0027）时报错。
  - 普通变量在内层遮蔽外层变量时告警 P0102。
  - 自动生成的内部实例与端口或用户实例重名时，只改内部实例名。循环、函数里创建的实例自动加后缀，如 `r_0`、`r_1`。
  - 生成 Verilog 时，若端口的扁平名与 `output reg` 的内部信号名冲突，直接报 G0150。例如，声明了 `output reg cnt`，就不能再用它的写使能名 `cnt$EN`、写入值名 `cnt$D_IN` 或中间存储信号名（如 `cnt_reg$EN`）。只检查实际使用的完整名字，`cnt$EN_next` 仍可用。
  - 读取端口生成的内部信号以端口名命名。例如读输入 `x` 生成 `x_BIT_0_CONCAT_x_BITS_1_TO_0___d4`，同时读 `output reg cnt` 和 `x` 生成 `IF_cnt_BIT_0_THEN_x_ELSE_1___d4`，不出现实现端口用的旁路线 `x_w`（`x_w_wget…`）和寄存器 `cnt_reg`。`output reg` 的写入值和写使能与模块内声明的寄存器一样以端口名命名，为 `cnt$D_IN`、`cnt$EN`；模块内另有用户声明的寄存器 `cnt_reg` 时，它保留自己的 `cnt_reg$D_IN`、`cnt_reg$EN`。其余内部名沿用 BSC 的规则，与老语法相同，见下表。具体化的默认模块名带哈希，见 §8.3。

    | 形式 | 例子 | 含义 |
    |---|---|---|
    | `变量名__h编号` | `low__h264`、`v__h1189` | 展开期的变量（`let` 绑定、函数参数）的值被多处使用时，单独生成的组合信号。`h` 指展开器的堆，编号是这个值在本模块展开中的分配序号；Prelude 或展开顺序改变时，编号可能移动 |
    | `表达式名___d编号` | `w_regs_0_PLUS_11_XOR_w_regs_0_BITS_10_TO_0_CON_ETC___d5` | 没有变量名的中间表达式。表达式名由操作数和运算拼成，如 `PLUS`、`XOR`、`BITS_10_TO_0`、`CONCAT`、`IF_c_THEN_a_ELSE_b` |
    | `表达式名__q编号` | `IF_x_BIT_0_THEN_1_ELSE_0__q1`、`CASE_sel_0_a_1_b_DONTCARE__q1` | 为满足 Verilog 写法而加的临时信号，如对表达式取位、`case` 表达式。原生模块按名字的拼写编号，同一个 key 从源码或 `.bo` 生成的结果相同 |
    | `MUX_目标__SEL_k`、`__PSEL_k`、`__VAL_k` | `MUX_r$write_1__VAL_1` | 几条规则或方法写同一个状态元素时，多路选择器的选择信号和各路的值 |

    表达式名达到 50 个字符时只保留前 46 个字符，再加 `_ETC`；名字中的 `$`、`.`、`'` 去掉，以数字开头时前面加 `_`。这些名字只用于组合逻辑的中间信号，不用于端口、实例和寄存器；在 Verilog 中声明为 `wire`，`case`、多路选择、系统任务结果等写成组合 `always` 块时声明为 `reg`，没有时钟。`EN__write`、`RDY__read` 中的两个下划线不是这类后缀，而是前缀 `EN_`、`RDY_` 加上以下划线开头的方法名 `_write`、`_read`。

  ```bsv
  module mkCount (output reg #(8) r = 0);
      reg #(8) r_reg = 1;  // 合法，用户声明的 r_reg 保留原名
      rule tick;
          r <= r + r_reg;  // 模块内读写寄存器 r
          r_reg <= r_reg + 1;
      endrule
  endmodule

  // 在父模块中
  let u <- mkCount;
  let y = u.r;             // 读输出端口，得到 Bit#(8)
  ```

### 5.2 端口驱动

- **`let` 声明局部变量，`=` 只更新变量，`assign` 驱动端口。**
  - 普通变量及其字段、元素、切片沿用 BSV 变量更新规则。局部接口变量赋值只改变绑定。
  - 本模块普通 `output` 和实例 `input` 用 `assign 左值 = 表达式;` 驱动。组合接口中的基本端口，以及通过别名、接口参数、函数返回值或实例容器访问的端口，也按此规则处理。左值在展开时求值，指向本模块 `input`、实例 `output` 或不是端口时报错。用 `=` 给端口赋值，或在 `rule` 中用 `<=` 写实例端口时，报 P0226，提示改用 `assign`。本模块 `output reg` 用 `<=` 写寄存器。
  - 左值是组合接口端口时，按 §5.4 执行单向整组连线。
  - `assign` 只能写在模块级和展开期的 `for`、`if` 中，禁止写在 `rule`、`method`、`function` 中。驱动记录不受块作用域限制。包围驱动的 `if` 条件必须是展开期常量，运行时条件写在右侧，如 `assign u.a = en ? x : 0;`。
  - **允许动态下标驱动。** 驱动端口切片时边界须在展开期确定。动态读取见 [§5.3](#53-读取)。
  - `assign` 使选中部分取右值，未选中的候选部分补零。全部候选部分计为已驱动，禁止重复驱动。

    ```bsv
    // us 有两个实例，sel 是运行时的 Bit#(1)
    let p = us[sel];
    assign us[sel].a = x;   // 等价于 assign p.a = x
    let a0 = us[0].a;       // sel == 0 ? x : 0
    let a1 = us[1].a;       // sel == 1 ? x : 0
    // assign us[0].a = z;  // 错误，重复驱动
    ```

  - `<=` 写入 `Reg` 或本模块 `output reg` 时，只更新选中部分，其余部分保持原值。

    ```bsv
    // rs 是两个 Reg#(Bit#(8)) 的向量，q 是 output reg Vector#(2, Bit#(8))
    let r = rs[sel]._read;  // 动态读取寄存器
    rule update;
        rs[sel] <= x;       // 另一个寄存器保持原值
        q[sel] <= x;        // q 的另一个元素保持原值
    endrule
    ```

  - **驱动端口不写 `let`。** 用 `let` 给端口赋值时报错，提示改用 `assign`。
  - **禁止遮蔽端口名。** 局部变量、实例和模式匹配变量都不能遮蔽端口名，包括 `if` 条件、`case` 分支和 `rule` 条件中的变量绑定。

    ```bsv
    // y 是本模块普通输出，u.a 是实例输入
    let t = x + 1;     // 绑定局部变量
    assign u.a = t;    // 驱动实例输入
    assign y = u.sum;  // 驱动本模块输出
    // u.a = t;        // 错误，驱动端口要写 assign
    // let y = u.sum;  // 错误，不能用端口名声明局部变量
    ```

  - 禁止在 `let {a, b} = ...` 或 `let 端口名 <- ...` 中重新绑定端口名。

    ```bsv
    // x 是本模块输入端口，y 是普通输出
    Maybe#(Bit#(8)) v = tagged Valid 123;
    // if (v matches tagged Valid .x) assign y = x; else assign y = 1;  // 错误，.x 遮蔽端口 x
    if (v matches tagged Valid .d) assign y = d; else assign y = 1;     // 合法
    ```

- **允许部分驱动，禁止重复驱动同一部分。** 本模块普通 `output` 和实例 `input` 可以整体赋值，也可以按位、切片、结构体字段或向量元素分别赋值。展开时按左值确定驱动范围，与右值无关。

  - 动态下标的驱动范围是按 §5.3 确定的所有候选部分的并集。两次驱动的范围有交集就报错。

  ```bsv
  // y 是 8 位普通输出，i 是 Bit#(2)，b 是 1 位数据
  assign y[i] = b;   // 驱动低 4 位，其中未选中的 3 位补零
  assign y[7:4] = hi;       // 合法，高 4 位在候选范围外
  // assign y[0] = 1;       // 错误，位 0 已计入第一次驱动
  ```

  - 候选位可以不连续。下例的 `j` 只能取 1 或 3，两处静态赋值可以驱动另外两位。

  ```bsv
  // y 为 Bit#(4)，sel 为 Bit#(1)
  Bit#(2) j = sel == 0 ? 1 : 3;
  assign y[j] = x[5];       // 位 1、3 均计为已驱动，未选中的一位补零
  assign y[0] = x[4];
  assign y[2] = x[3];
  ```

  - 整体赋值覆盖基本端口的全部打包位，包括联合体的无效载荷位。直接赋值、通过实例传递和整组连线均保留 `pack` 的结果。

  ```bsv
  // 以下赋值是独立示例。y 的类型为 Word，x 是 8 位数据
  typedef union tagged { Bit#(8) Wide; void Nil; } Word deriving (Bits);
  assign y = tagged Wide x;  // pack(y) 为 {1'b0, x}，驱动全部 9 位
  assign y = ?;       // 同样驱动全部 9 位
  assign b.x = a.x;   // b.x 是组合接口中的基本端口，整体驱动
  ```

  - 部分驱动要求所选部分具有确定且独立的打包位范围。若自定义 `Bits` 把两个字段混合编码，无法独立替换其中一个字段，须整体赋值。

  ```bsv
  // Coupled 的编码为 {a, b ^ a[1] ^ a[0]}
  assign z = Coupled{a:x[1:0], b:0};   // 合法
  // assign z.a = x[1:0];     // 即使去掉整体赋值，也不能独立替换 a
  ```

  - 通过别名、接口参数访问同一端口时，共享驱动记录。`us[0].a` 和 `us[1].a` 属于不同实例，`u.a[0]` 和 `u.a[1]` 是同一端口的不同位。
  - 展开时按实际驱动范围检查多驱动，包含 `for` 和 `if` 中的赋值。报错指出端口、重复驱动的部分和两处赋值位置。

  ```bsv
  let p = u;
  assign u.a = x;
  let y = p.a;     // 读回 x
  // assign p.a = z;      // 错误，重复驱动 u.a
  ```

- 普通变量允许多次赋值，最后一次生效。运行时条件可生成多路选择器。需要默认值和条件覆盖时，先在变量中计算，再驱动端口。
- 本模块普通 `output` 和实例 `input` 在展开结束时检查未驱动的部分，告警并仅将未驱动的部分补零。整个端口未驱动时接 `unpack(0)`。读取未驱动的部分得到补零后的值。
- `assign y = ?;` 表示用户不关心该值，计为一次驱动，不告警，沿用 BSV 的 `?` 语义。
- 本模块普通 `output` 和实例 `input` 的连续赋值表达式不能带隐式条件。报错指出端口和表达式。

  ```bsv
  // y、w、z 是 8 位普通输出，u.a、u.b 是实例输入
  assign y[3:0] = 4;   // 未驱动：y[7:4] 告警 G0131 并补零，y 为 8'h04
  assign w = ?;        // ?：普通输出显式赋值，不告警
  assign u.a = ?;      // 实例输入同样不告警
  // 普通输出 z 和实例输入 u.b 未驱动，告警并接 unpack(0)
  // assign z = fifo.first;    // 错误，z 的驱动带隐式条件
  // assign u.b = fifo.first;  // 错误，u.b 的驱动带隐式条件
  ```

### 5.3 读取

- 端口驱动形成持续有效的组合逻辑。读取端口得到它的最终值，与驱动语句的先后无关。每一位只驱动一次，读到的就是该位唯一的驱动值。
- **读取不受驱动顺序限制。** 本模块普通 `output` 和实例 `input` 可以在驱动之前读取，得到最终值；未驱动的部分按 §5.2 补零。函数、闭包和回调中的读取同样不受限制。实例 `output` 和本模块 `input` 随时可读。
- **端口之间形成组合环时报 G0032。** 按位判断，同一端口不同位之间的依赖不构成环。穿过实例的组合环见 [§7](#7-组合环检查)。

  ```bsv
  // 最终值与驱动顺序无关。y、w 是 8 位普通输出，u.a 是 8 位实例输入
  let lo = y[3:0];              // 先读后驱动，lo 为 y[3:0] 的最终值 4
  assign y[7:4] = lo + 1;       // 依赖的是另外 4 位，不构成环
  assign y[3:0] = 4;            // 最终 y 为 8'h54，各行换序结果相同
  assign w = u.a + 1;           // 读到 u.a 的最终值 x
  assign u.a = x;

  // 组合环。p、q 是 8 位普通输出
  // assign p = q + 1; assign q = p;   // 错误，G0032
  ```

- **展开期使用端口值时，所用的位必须已经驱动。** 静态 `if`、`case` 的条件，驱动的静态条件和下标，子模块的值实参等，需要在展开时求出端口的值。此时所用的位如果还没有驱动，报 G0130。

  ```bsv
  // x、y 是 8 位普通输出，a 是输入
  assign x = 5;
  if (x == 5) assign y = a; else assign y = 0;   // 合法，展开时 x 已知为 5
  // 若把 assign x = 5; 移到 if 之后，报 G0130
  ```

- **允许动态下标读取。** 动态读取实例或接口向量时，沿用 `Vector` 的选择语义。固定宽度的动态切片可读。

  ```bsv
  // 同 §5.2，us 有两个实例，sel 是运行时的 Bit#(1)
  let s = us[sel].sum;  // 读实例输出
  let z = us[sel].a;    // 读实例输入的最终值
  ```

### 5.4 整组连线

- 基本端口沿用[驱动规则](#52-端口驱动)和[读取规则](#53-读取)。本模块用 `f.x`、`f[i].x`、`f.g.x` 访问，实例用 `u.f.x` 等路径访问。

  ```bsv
  assign so.x = si.x;
  assign so.valid = si.valid;
  assign si.ready = so.ready;
  for (Integer i = 0; i < 4; i = i + 1) assign co[i].x = ci[i].x;
  ```

- **`A <> B;` 按字段方向整组连线，两端可以互换。** A、B 可以是本模块或实例的组合接口、组合接口向量或其元素。
  - 被驱动: 本模块`output`、实例`input`; 提供值: 本模块`input`、实例`output`
  - `assign` 和 `<>` 对整组连线使用相同的类型匹配规则。本模块与实例相连时接口类型相同，如 `si <> u.si;`。两端同为本模块或同为实例时接口类型互为 `Flipped`，如 `so <> si;`、`u1.so <> u2.si;`。仅字段相同的两个不同接口类型不能直接整组连线。
  - 端口归属由实际引用决定。别名、参数传递、解构和变量改绑后，按当前引用的端口检查。变量改绑不改变此前保存在元组或其他变量中的引用。

    ```bsv
    // a、b 是本模块的组合端口，类型互为 Flipped
    let {p,q} = tuple2(a,a);
    p <> b;  // 等价于 a <> b
    ```

  - 整组连线 `assign` 和 `<>` 均按上述类型匹配规则参与类型推断。支持推断数据类型、接口类型和数值类型参数，包括向量长度。可以先连接两个尚未确定类型的实例，再用其他连线确定类型。推断不改变端口的驱动。
  - 类型信息不足时要求显式指定类型实参或标注接口类型。类型冲突时报错。
  - 推断要知道两端分别属于本模块还是实例。本模块端口、用 `<-` 绑定的实例及其别名（包括改绑到另一个这样的别名）归属已知。函数返回值和元组解构得到的端点归属未知。归属未知、且实例的接口类型本身是待定的类型参数时（如 `mkSlice` 的 `ifc`），无法判断两端应为同一类型还是互为 `Flipped`，报 T0163，提示标注接口类型或给出类型实参。

    ```bsv
    let w <- mkSlice;                       // mkSlice: interface ifc up, interface Flipped#(ifc) down
    match {.a, .b} = tuple2(w.up, w.down);
    a <> si;                                // 只有这一条连线时报 T0163
    w.down <> so;                           // 加上这条直接连线后，ifc 推断为 si 的类型
    ```

    ```bsv
    // si 是 StreamIn#(Bit#(8))，so 是 StreamOut#(Bit#(8))
    let u <- mkPass;
    let v <- mkPass;
    u.so <> v.si;    // 两个实例的 t 必须相同
    si <> u.si;      // 推断 u 和 v 的 t 都为 Bit#(8)
    v.so <> so;
    ```

  - 字段名、类型要一一对应, 每个字段恰好一边被驱动, 否则报错并列出不匹配的字段
  - 整组连线等价于逐个基本端口用 `assign` 驱动，参与重复驱动检查。`Vector` 的长度必须相同，元素按下标配对。
  - 零长度向量仍须检查元素类型和端口方向。通过别名访问或嵌套在其他接口中时规则相同。

    ```bsv
    // a、b 都是本模块的 Vector#(0,D)，D 只有一个 input 字段
    // a <> b;  // 错误，两端方向相同
    ```

  - **整组连线逐字段处理动态读取和动态驱动。**

    ```bsv
    // ci 有两个 StreamIn，u.si 是实例的 StreamIn，sel 是运行时的 Bit#(1)
    ci[sel] <> u.si;       // 选中一路提供 x 和 valid，另一路的 ready 为 False
    // assign ci[0].ready = True; // 错误，两个 ready 均已驱动
    ```

  - `<>` 是原生连线语法，也用于连接两个基本端口（§5.5），无需导入 `Connectable`，允许用于模块级和展开期的 `for`/`if`。
  - `mkConnection` 沿用现有 BSV 规则。
- **`assign A = B;` 的左边是组合接口端口时，只允许单向连线。** 类型匹配后，每一对基本端口都必须由 B 向 A 提供值。双向连线用 `<>`。
- **给局部接口变量或局部接口向量的元素赋值，只改变该处的绑定**，规则同 [§5.2](#52-端口驱动) 的局部接口变量，不驱动端口。通过别名整组连线用 `<>` 或 `assign`。

  ```bsv
  // src 和 u.d 是同类型的单向输入接口，src 属于本模块，u.d 属于子实例
  let p = u.d;
  let q = p;
  p = src;    // p 改为引用 src，q 仍引用 u.d
  q <> src;   // 驱动 u.d，等价于 assign u.d = src;
  ```

  ```bsv
  // DataIn 只有一个 input 字段 x。src 属于本模块，u.d 和 v.d 属于子实例
  Vector#(2, DataIn) refs = replicate(u.d);
  refs[0] = v.d;       // 更新局部向量，refs[1] 仍引用 u.d
  assign refs[0].x = data;    // 驱动 v.d.x
  assign u.ds[0] = src;       // ds 是实例的接口向量端口，整组驱动第 0 个元素
  ```

### 5.5 基本端口的连线

- **`A <> B;` 连接两个基本端口，方向由编译器推断，两端可以互换。** 方向规则与组合接口的整组连线相同（§5.4）：被驱动的是本模块 `output`、实例 `input`；提供值的是本模块 `input`、实例 `output`。连线等价于用 `assign` 从提供值的一端驱动被驱动的一端，生成的 RTL 相同。

  ```bsv
  module mkTop (input #(8) a input #(8) b output #(8) y output #(8) z);
      let u <- mkPass;      // mkPass 有 8 位输入 a 和输出 y，assign y = a;
      let v <- mkPass;
      u.a <> a;             // 同 assign u.a = a;    本模块 input 驱动实例 input
      v.a <> u.y;           // 同 assign v.a = u.y;  实例 output 驱动另一实例的 input
      y <> v.y;             // 同 assign y = v.y;    实例 output 驱动本模块 output
      z <> b;               // 同 assign z = b;      本模块 input 直通本模块 output
  endmodule
  ```

- **写的时候不用区分方向，但两端必须恰好一个提供值、一个被驱动。** 方向由端口的声明和归属决定，与书写顺序无关，两端对调后含义和 RTL 都不变。
- **一个提供值的端口可以连接多个被驱动的端口**，每个目标写一条 `<>`。每个被驱动的端口只能有一个来源。要让两个被驱动的端口取同一个值，把它们分别连到同一个来源；直接写 `u.a <> v.a` 时两端都没有来源，报错（见下）。

  ```bsv
  a <> u.a;          // 与 u.a <> a; 等价（二者只写一条），生成 assign u$a = a
  a <> v.a;          // a 同时驱动 u.a 和 v.a
  u.y <> w.a;        // 与 w.a <> u.y; 等价，生成 assign w$a = u$y
  p <> u.y;          // u.y 同时驱动 w.a 和本模块输出 p
  ```
- 两端都必须是整个基本端口：本模块或实例的端口，或组合接口中的基本字段，如 `u.si.x`、`co[i].x`（下标可以是运行时值，规则同 §5.3）。两端的数据类型必须相同。
- 以下情况报错：

  ```bsv
  // u.a <> v.a;       // 错误，T0162：两端都被驱动，没有来源
  // a <> u.y;         // 错误，T0162：两端都提供值，两个来源冲突
  // u.a <> a + 1;     // 错误，T0162：a + 1 不是端口，改用 assign u.a = a + 1;
  // n.a <> a;         // 错误，T0162：n.a 是 Bit#(4)，a 是 Bit#(8)
  // u.a <> cnt;       // 错误，P0226：cnt 是 output reg，由规则中的 <= 写入
  ```

  端口的一部分（切片、数据向量的元素）也不能用 `<>` 连接，用 `assign`。
- 其余规则与 `assign` 相同：参与重复驱动检查（G0129）；条件端口不存在时报 G0143；只能写在模块级和展开期的 `for`、`if` 中；实例的类型参数可以由连线推断。作为综合根的老语法模块也可以用 `<>` 连接实例端口。

  ```bsv
  Vector#(3, MkRelayIfc#(Bit#(8))) us;   // mkRelay#(type t)：input t a、output t y
  for (Integer i = 0; i < 3; i = i + 1) begin
      us[i] <- mkRelay;
      if (i == 0) us[i].a <> x;          // x 是本模块的 Bit#(8) 输入
      else us[i].a <> us[i-1].y;
  end
  y <> us[2].y;
  ```

- **写法约定**：整个端口对整个端口的纯连线用 `<>`；驱动值带逻辑、是常量或 `?`，或只驱动端口的一部分时，用 `assign`。见[设计决策](#1311-基本端口用--连线)。

## 6. 实例化与连线

### 6.1 实例化

- 新语法模块体内可以实例化老语法模块。老语法模块也可以实例化新语法模块。这样的老语法模块若单独综合（带 `(* synthesize *)` 或用 `-g` 指定），只能作为综合根（如测试平台），不能再被其他模块实例化，否则报 G0145；不单独综合时，按上游规则内联到使用它的模块中，不受此限。G0145 按 Verilog 模块名识别，所以一个设计中不能有两个同名的老语法综合模块；上游同样会让它们互相覆盖同名的 `.v`。

```bsv
(* synthesize *)
module mkTb (Empty);         // 单独综合的老语法模块，实例化了新语法模块 mkPass
    let u <- mkPass;         // mkPass 有 8 位输入 a 和输出 y，assign y = a;
    assign u.a = 1;
endmodule

(* synthesize *)
module mkOuter (Empty);
    let t <- mkTb;           // 错误，G0145：mkTb 只能作为综合根
endmodule
// 去掉 mkTb 的 (* synthesize *) 后，mkTb 内联到 mkOuter 中，合法
```

- 接口类型由模块名和实参确定(如`MkExampleIfc#(w, t)`), 实例化时不用写
- 类型实参写在 `#(...)` 里, 值实参写在 `(...)` 里, 各自按声明顺序传入。没有的部分整组省略
  - 类型实参要么全写, 要么全省; 值实参必须全部写出
  - 可以用在任何表达式里, 包括把模块作为参数传给函数
  - `#(...)` 只能跟在直接引用新语法模块声明的名字后面。按当前作用域解析，允许使用包名限定。局部别名或老语法包装模块即使返回相同的接口类型，也不能使用这组类型实参。

    ```bsv
    // Lib 中的 mkN 是新语法模块，mkOther 是老语法包装模块
    let mkN = mkOther;
    let v <- mkN;             // 合法，使用局部绑定
    // let u <- mkN#(8);      // 错误，mkN 在此处是局部变量
    let u <- Lib::mkN#(8);    // 合法，直接引用 Lib 中的模块声明
    ```

  - 类型实参全省时，根据值实参的类型、端口连线、已知类型的端口或变量、接口类型标注推断。例如值参数 `Vector#(n, Integer) coeffs` 的实参长度给出 `n`，`Bit#(w) init` 的实参 `4'd5` 给出 `w = 4`。逐字段连线和[整组连线](#54-整组连线)均参与推断。
    - 只在模块体内使用的类型参数无法从连线推断。推断失败时报 T0163，指出实例和类型形参名，需要全写类型实参或标注接口类型。例如 `mkInit(5)` 的字面量没有位宽，推不出 `w`。
    - 写出的类型实参与值实参的类型冲突时，报普通的类型错误，如 `mkFilter#(4)(cs)` 中 `cs` 的长度为 3 时报 T0020。

    ```bsv
    // si 是 StreamIn#(Bit#(8))，mkPass 的端口 si 是 StreamIn#(t)
    let u <- mkPass;
    si <> u.si;  // 推断 t = Bit#(8)
    ```

```bsv
let u1 <- mkExample#(16, Bit#(8))(4);           // 全写: w=16, t=Bit#(8), depth=4
let u2 <- mkExample(4);                         // 全省类型实参: w、t 由连线推断
MkExampleIfc#(16, Bit#(8)) u3 <- mkExample(4);  // 标注接口类型(现有 BSV 写法)
let u4 <- mkTest;                               // 无模块参数的情况
```

- 实例化用`<-`(`let 实例名 <- ...;`或`接口类型 实例名 <- ...;`), 不提供`模块名(实参) 实例名;`简写: 无参数时`mkTest u4;`和现有变量声明语法冲突, 为统一带参数的也不提供

- 模块别名（见 §8.1）按无参数模块实例化，如 `let u <- mkExample_w8;`。别名没有参数，不能再写 `#(...)` 或值实参。

- 综合与具体化(带参数的新语法模块怎么生成独立的 Verilog module、怎么命名)见 §8

- **默认时钟和复位隐式提供**。`CLK`、`RST_N` 不写在端口列表里, 实例化时可用 `clocked_by`、`reset_by` 指定。模块属性(如 `clock_prefix`)沿用 BSC 规则, 无需写 `synthesize`, 作用于每个具体化模块
  - `(* no_default_reset *)` 去掉 `RST_N`。`(* no_default_clock *)` 去掉 `CLK` 引脚：模块仍有默认时钟，基本端口仍属于默认时钟域，也就是实例化它的模块所在的时钟域，只是没有引脚，实例化时不连 `CLK`。这与老语法不同，老语法的 `no_default_clock` 是真的没有默认时钟。时钟参数和挂在它们上面的状态不受影响
  - 没有 `CLK` 引脚的模块内，不能有需要默认时钟的东西：默认时钟域中的寄存器（含 `output reg`）、调用系统任务（如 `$display`）的规则、带 `CLK` 引脚的子模块。有则报 G0149 并逐一列出。没有引脚的子模块可以使用
  - 两个属性常一起用于纯组合模块。只写 `no_default_clock` 时，`RST_N` 仍保留
  - 有 `no_default_reset` 时，`output reg` 和模块体内的 `reg` 不能写初值：初值由默认复位赋予，写了就在声明处报 P0225。不写初值的寄存器不复位

  ```bsv
  (* no_default_clock, no_default_reset *)
  module mkPass (input a output y);
      assign y = a;  // module mkPass(a, y)：没有 CLK 和 RST_N
  endmodule
  ```

- **额外时钟和复位作为模块参数, 按声明顺序传入**。基本端口(含组合接口字段)属于模块的默认时钟域。

  ```bsv
  module (Clock c2, Reset r2) mkMixed (output reg #(8) count = 0);
      Reg#(Bit#(8)) slow <- mkReg(0, clocked_by c2, reset_by r2);  // 内部寄存器使用 c2
      rule tick; count <= count + 1; endrule
      rule tock; slow <= slow + 1; endrule
  endmodule

  // 在父模块中，c2、r2 按位置传入
  let u <- mkMixed(c2, r2, clocked_by c1, reset_by r1);  // u.count 使用 c1
  let v <- mkMixed(c2, r2);  // v.count 使用父模块的默认时钟
  // assign u.c2 = c2;  // 错误，c2 是模块参数
  ```

### 6.2 实例端口的连线

```bsv
module #(numeric w) add (
    input      Bit#(w) a, b
    output     Bit#(w) sum
);

  assign sum = a + b;

endmodule

module top (
  input  Bit#(8) a, b
  output Bit#(8) sum
  output Bit#(8) fi
);

  let u1 <- add#(8);
  let u2 <- add#(8);

  assign u1.a = a + 1;       // 本模块输入驱动实例输入
  assign u1.b = b + 2;
  assign fi   = u1.a + 3;    // 读实例输入的最终值
  assign u2.a = fi + 4;      // 读本模块输出的最终值
  assign u2.b = u1.sum + 5;  // 实例输出驱动另一实例的输入
  assign sum  = u2.sum + 6;  // 实例输出驱动本模块输出

endmodule
```

- 端口之间的纯连线也可以写成 `<>`，如 `u2.b <> u1.sum;`，见 §5.5。
- 实例端口写成 `实例名.端口名`，子接口端口写成 `实例名.子接口名.端口名` 或 `实例名.子接口名[i].端口名`。父模块中对应的 Verilog 信号默认按 `实例名$端口名` 命名，如 `u1$a`、`u$si_ready`、`u$ci_0_x`。重名处理见 §5.1。

- 父模块（包括作为综合根的老语法模块）驱动实例输入的规则见 [§5.2](#52-端口驱动)，包括通过接口参数访问、部分驱动、运行时条件、隐式条件、未驱动和显式 `?`。顶层 `input` 由外部驱动，不补零。
- **实例输入的驱动每拍生效，与用户规则是否触发无关。** 编译器为每个实例输入生成一条内部规则，每拍把最终的驱动值送入实例。这条规则与用户规则一起调度，遵循普通的读写先后：读该实例输出的规则排在它之后。它在 `-show-schedule` 等调度信息中按端口命名，如 `connect_u1_a`、`connect_us_1_ci_0_x`；内联模块中的实例带上外层实例名，如 `connect_p_u_a`。RTL 中没有这条规则的信号。
  - 驱动值不能带隐式条件，否则报 G0133。
  - 驱动值必须与实例输入处于同一时钟域，否则在驱动处按端口名报一次 G0007。
  - 经过实例形成组合环时报 G0032，见 [§7](#7-组合环检查)。

  ```bsv
  FIFO#(Bit#(8)) f <- mkFIFO;
  let u <- mkPass;            // 同 §6.1 的例子
  // assign u.a = f.first;    // 错误，G0133：f.first 带隐式条件（FIFO 非空）
  ```

- 实例 `output` 未读告警 G0134 默认关闭，用 `-warn-unread-instance-output` 开启。读到的值在设计中被用到才算读过，包括在本模块的方法里用到；`let unused = u.y;` 之后不再使用，仍会告警。老语法接口沿用 BSV 的方法调用和字段更新规则。

## 7. 组合环检查

- 在 BSC 已知的组合路径中，实例连线形成组合环时，BSC 在调度前报 G0032，指出源码端口路径，如 `u.a → u.o`。检查覆盖单个实例、多个实例及内联模块。不能降级此错误。

```bsv
let u <- mkPass;          // mkPass 中 assign y = a;
// assign u.a = u.y;      // 错误，G0032，环经过 u.a (u.a = u.y)
```

- 同一模块内端口之间的组合环也报 G0032，按位判断，见 §5.3。
- 穿过实例的检查以整个端口为单位，按结构判断。条件互斥或只有部分字段形成环也会报错。可拆分端口、将选择逻辑移入同一模块或加入寄存器。
- BVI 须用 `path` 声明所有实际存在的组合路径。无组合路径时省略 `path`。BSC 按声明检查，不因缺少 `path` 单独告警，也不解析外部 Verilog 推导路径。生成的 Verilog 文件头列出已知的输入到输出组合路径。外部连接形成的组合环由[系统集成阶段检查](report.md#126-外部-ip-的组合环检查)。

  ```bsv
  // 外部 IP 实现 SUM = A + B
  path (A, SUM);
  path (B, SUM);
  // 若输入到输出只经过寄存器，不声明该路径
  ```

## 8. 独立生成

### 8.1 综合根与实参

- 新语法顶层用 `bsc -g` 指定，只能带 `Clock`、`Reset` 参数。这些参数成为顶层的时钟和复位端口，命名与作为子模块时相同，如 `c2`、`r2`。标注 `(* synthesize *)` 时忽略该属性并告警，提示用 `-g` 指定顶层。老语法独立综合模块保留原有入口和调用协议。带其他参数的模块先用模块别名固定实参，再用 `-g` 选择别名。
- **模块别名为一组实参指定固定的模块名。** 别名只能写在包顶层。右侧与[实例化](#61-实例化)写法相同，目标可用包名限定。目标有类型参数时须在 `#(...)` 中写出全部类型实参，因为别名没有连线可供推断。

  ```bsv
  // 见 §4.2: mkExample #(numeric w, type t) (Integer depth)
  module mkExample_w8 = mkExample #(8, Bool)(16);
  ```

  - 别名是无参数的新语法模块，模块体就是目标在这组实参下的模块体，不生成包装层。接口类型是目标的生成接口，如 `MkExampleIfc#(8, Bool)`。
  - 只在 `-g` 指定时作为综合根，如 `bsc -verilog -g mkExample_w8 X.bsv`。被生成的父模块实例化时，别名作为子模块生成。
  - 别名沿用目标模块的属性，本身不能带属性。
  - 直接实例化同一组实参 `mkExample#(8, Bool)(16)` 时，仍按 [§8.3](#83-命名) 生成另一个模块，不改用别名。需要可读的名字时实例化别名。
  - 实参遵循普通实例化的作用域、类型和展开规则。可以用 `noClock`、`noReset` 固定时钟和复位，也可以同时固定其他参数。直接写 `Clock`、`Reset` 或使用它们的 `typedef`，规则相同。

  ```bsv
  module (Clock c, Integer k) mkFoo (output #(8) y);
      assign y = fromInteger(k);
  endmodule
  module mkFoo5 = mkFoo(noClock, 5);
  ```

  - 选择 `-g mkFoo5` 生成 `mkFoo5.v`，输出为 `5`，没有额外的 `c` 引脚。默认时钟和复位仍按原有规则处理。若要保留外部时钟输入并固定 `k`，可以在带 `Clock c` 参数的包装模块中写 `let u <- mkFoo(c, 5);`。包装模块的形参只在其作用域内可见。
  - 即使目标只有时钟或复位形参，也可以定义别名。例如 `module mkCdcOff = mkCdc(noClock);` 与直接选择 `-g mkCdc` 的端口不同，见 [§4.5.3](#453-时钟复位为空)。
  - 以下情况报错：
    - 别名写在模块内；
    - 右侧不是新语法模块的实例化，如老语法模块、局部变量或另一个别名；
    - 目标有类型参数但未写全；
    - 目标既没有类型参数也没有值参数，此时直接用 `-g` 选择目标。
- **单根串行、深度优先。** 父模块按实际执行顺序求出实例的实参。首次遇到一个 key 时进入该子模块，子模块按 §8.3 定名，完成调度和组合路径分析后返回父模块，再处理下一个实例。未执行的分支不生成模块，也不占用名字，包括外部模块名。
- 同一棵树中，普通的跨包调用也按上述顺序处理。每个 key 的模块体只展开一次。父模块使用子模块的实际调度结果，不能仅凭端口列表推断组合路径。`genPackageName` 取模块的定义包名。
- **一次编译可以用多个 `-g` 选择多个综合根。** 它们共用同一 key 的定义，各自写一份 `.vlist`。先按上游规则生成老语法综合模块（被实例化的先生成），再按 `-g` 的书写顺序处理原生综合根。展开期副作用（如 `messageM`、文件读写）和诊断都按这个顺序发生；几个根共用的具体化只在第一个用到它的根下展开一次。
- **出错时，默认在第一个错误处停止。** 加 `-continue-after-errors` 时，一个原生综合根出错后继续处理其余的根：每个出错的根报告自己的错误；成功的根照常生成并写 `.vlist`，出错的根不写；最后编译失败。同一个出错的具体化只报一次，其他用到它的根随之失败，不再重复报告。

  ```bsv
  // mkLog 每次展开向文件追加一行
  let a <- mkLog(3);
  let b <- mkLog(1 + 2);  // 同一个 key，合计追加一行
  assign a.x = x;
  assign b.x = a.y;       // 两条实例的连线独立
  ```

- **允许递归实例化。同一实例路径上重复出现相同 key 时报错。**

  ```bsv
  // mkTree 的值参数为 Integer n
  if (n > 0) begin
      let a <- mkTree(n - 1);  // 合法
      let b <- mkTree(n - 1);  // 合法，不同分支
      // let c <- mkTree(n);   // 错误，递归环
  end
  ```

- 综合根深度为 0, 每进入一个独立生成的新语法子模块加 1。内联模块不计深度, 也不中断递归环检查
  - `Top → A(4) → B(内联) → C` 深度为 2
  - `Top → A(4) → B(内联) → A(4)` 报递归环错误
- 任一实例路径的深度超过 `-specialization-max-depth n` 时报错，默认 64。同一子树从多条路径到达时按最长路径检查，与实例声明顺序无关。纯内联递归沿用 BSC 的展开步数限制。
  - `-specialization-max-depth 2` 允许 `Top → A → B`, `Top → A → B → C` 则超限
- 一次编译中按模块定义统计不同 key 的数量，有多个综合根时合计。首次超过 `-specialization-warn-limit n` 时告警一次，默认 64，设为 0 关闭告警。

```bsv
for (Integer i = 0; i < 70; i = i + 1) begin
    let l <- mkLane(i);       // 70 个不同的 key，超过默认的 64 个时告警一次 G0140
end
```

### 8.2 具体化 key

- key 包含包名、模块名、全部类型实参和参与具体化的值实参。类型先归一化，如 `TAdd#(8,1)` 记为 `9`。普通值实参取展开期常量，不生成 Verilog `parameter`。
- 接口类型作为类型实参时, 和其它类型实参一样进入 key, 可以独立生成

  ```bsv
  // mkSlice 的类型参数为 type ifc，见 §4.4
  let u <- mkSlice#(StreamIn#(Bit#(8)));  // 传入接口类型，独立生成
  ```

- `Clock`、`Reset` 参数不要求为常量。非空时各实例分别连接，如 `mkMixed(c2, r2)` 和 `mkMixed(c3, r3)` 共用同一个 Verilog module（§6.1）。直接调用时传入的 `noClock`、`noReset` 记入 key。模块别名使用自己的 `包名::别名`，见 [§4.5.3](#453-时钟复位为空)。
- 带 `function`、`module` 或接口实例参数的模块内联进父模块，不单独具体化。组合类型中包含接口实例时同样内联，其中的普通数据仍须通过静态检查。

  ```bsv
  module (Reg#(Bit#(8)) src) mkTap (output #(8) y);
      assign y = src;
  endmodule

  // 在父模块中
  Reg#(Bit#(8)) r <- mkReg(0);
  let u <- mkTap(r);  // 传入接口实例，内联
  ```

- 完整 key 按声明顺序记录 `包名::模块名|参数名=值|...`。类型名带包名，字符串按 BSV 字面量转义。实参按值比较，例如 `SpecGraph::mkTree|n=2` 和 `P::mkTag|tag="red"`。枚举等构造写构造名，如 `mode=Fast`、`m=Invalid`、`m=Valid(3)`。具体编码见[实现笔记](impl.md#53-具体化身份与命名)。
- 模块别名没有参数，key 为 `包名::别名`，如 `SpecAlias::mkExample_w8`。它与直接写出的同一组实参是不同的 key。

### 8.3 命名

- **诊断信息和 `-v` 输出用完整 key 和实例化位置表示模块**，例如 ``During elaboration of `P::mkLane|k=5' at "Top.bsv", line 36, column 20.``。
- 在具体化中调用 `genModuleName` 返回该具体化的最终名，包括用 `setModuleName` 指定的名字。调用后名字即确定。

```bsv
module (Integer k) mkLane (output #(8) y);
    String nm = genModuleName;      // 该具体化的最终名，如 mkLane_<哈希>
    messageM("lane " + integerToString(k) + " is " + nm);
    assign y = fromInteger(k);
endmodule
```

- **没有参与具体化的参数，保留原名。** 例如无参数的 `mkTop` 和仅有非空 `Clock`、`Reset` 实参的 `mkCell`。模块别名保留自己的名字，如 `mkExample_w8`、`mkFoo5`。直接实例化时传入 `noClock` 或 `noReset`，按下一条命名，见 [§4.5.3](#453-时钟复位为空)。
- **有参与具体化的参数，默认名为 `模块名_哈希`。** 模块名不含包名。哈希由完整 key（[§8.2](#82-具体化-key)）算出，写作 16 位小写十六进制数字，算法见[实现笔记](impl.md#53-具体化身份与命名)。完整 key 就是生成的 `.v` 中 `// key:` 一行的内容。
  1. **去重以 key 为单位。** 同一个 key 的所有实例共用一份模块定义。key 不同就生成不同的模块，即使生成的 RTL 完全相同也不合并。例如某个参数不影响硬件时，`mkX#(1)` 和 `mkX#(2)` 仍生成两个模块。
  2. **名字只由 key 决定。** 实例名、实参的写法（如 `3` 与 `1+2`）、实例化的先后、展开期分支、同时编译的其他综合根、生成的内容和输出目录中已有的文件，都不影响名字。不同包的同名模块 key 不同，名字也不同。Verilog 和 Bluesim 使用相同的名字。
  3. **名字在本次编译内唯一。** 最终名与本次设计中的其他模块重名时报 G0141，见本节最后一条。两个不同 key 的哈希相同时也报 G0141，编译器不自动改名，可用 `setModuleName` 为其中一个指定名字；同一模块名下有 1 万个 key 时，这种情况的概率约为 3×10⁻¹²。

  ```bsv
  // 先 import P::*，定义见 specialization/P.bsv
  let a <- mkOffset#(8)(3);     // key 为 P::mkOffset|w=8|d=3，生成 mkOffset_bb3ef77d53aaa782
  let b <- mkOffset#(8)(1+2);   // 同一个 key，与 a 共用定义
  let c <- mkOffset#(16)(3);    // P::mkOffset|w=16|d=3，生成 mkOffset_99955b6712effeee
  let d <- mkTag("red");        // P::mkTag|tag="red"，生成 mkTag_760ff9cb03eacec1
  ```

  ```bsv
  // 独立示例。P 和 Q 各自定义 mkOffset，实参相同，完整 key 不同
  let a <- P::mkOffset#(8)(3);    // mkOffset_bb3ef77d53aaa782
  let b <- Q::mkOffset#(8)(3);    // mkOffset_c1bccb4d0eaa937f
  ```

- **名字随 key 变化。** 重命名包、模块或参数，改变实参，或升级后编译器改变了 key 的编码，都会得到新名字，旧文件留在目录中。下游脚本不要写死哈希名，应从清单或 `.v` 的 `// key:` 行取得；需要可读、固定的名字时用模块别名或 `setModuleName`。

- **可以在模块体中用 `(* setModuleName = 表达式 *)` 为具体化指定模块名，代替默认名。** 表达式是 `String` 变量或字符串字面量，通常由模块参数经 `if/else` 算出。

  ```bsv
  module #(numeric w) mkFifo (input #(w) din  output #(w) dout);
      String nm = (valueOf(w) == 8) ? "fifo_byte" : "fifo_w" + integerToString(valueOf(w));
      (* setModuleName = nm *)
      let core <- mkFifoCore#(w);
      ...
  endmodule
  // mkFifo#(8) 生成 fifo_byte，mkFifo#(16) 生成 fifo_w16
  ```

  - 执行到该属性时确定本模块的名字。它可以写在子模块实例化之后，实例化子模块不影响定名。没有该属性时，在调用 `genModuleName` 或模块体结束时（以先到者为准）取默认名。调用 `genModuleName` 之后再执行到该属性，或一个模块执行到第二处，报 G0146。
  - 值须在展开时求成常量 `String`，且是合法的普通 Verilog 标识符：字母或 `_` 开头，只含字母、数字和 `_`，不是 Verilog 关键字。否则报 G0146。名字应由模块参数算出；编译器不检查这一点，每个 key 在一次编译中只展开一次，同一个 key 总得到同一个名字。
  - 两个不同的 key 得到同一个名字时报 G0141，指出两个 key 及其实例位置。与默认名或设计中的其他模块同名时，同样报 G0141。不同的编译之间不查重，见 [§2.5](#25-适用场景) 的适用场景。
  - 只对具体化生效。在无参数模块、综合根、模块别名和内联模块中，该属性被忽略，并告警 G0147。
  - 指定的名字不进入 key。

- 递归实例化同样按 key 命名。以 [`mkTree`](specialization/SpecGraph.bsv) 为例，调用 `mkTree(2)` 生成 `n=2`、`1`、`0` 三个具体化，名字依次为 `mkTree_452aa21d790d27ac`、`mkTree_19c9e57767dadfb3`、`mkTree_c43427ac4c5db172`。子模块先完成生成，在清单中排在父模块之前（§8.4）。
- 按最终 Verilog 名检查本次设计中的重名，包括 `-remove-dollar` 转换、固定名、`setModuleName` 指定的名字、老语法模块和 BVI 外部模块。不同定义占用同一名字时报错并指出双方。例如用户定义了模块 `mkOffset_bb3ef77d53aaa782`，就不能同时使用 `P::mkOffset#(8)(3)`。

### 8.4 生成、检查与增量编译

**每次编译整体重新生成，覆盖输出目录中的同名文件**，适用场景见 [§2.5](#25-适用场景)。旧文件不影响命名，可以留在目录中。

- 原生具体化的 `.v` 在 BSC 原有注释之后加一行完整 key，只供阅读，编译器不读取，也不做任何检查。老语法模块的 `.v` 与上游 BSC 相同。

  ```verilog
  // key: SpecGraph::mkTree|n=2
  ```

- **生成结果是确定的。** 同一个编译器、同样的源码和选项，生成的文件逐字节相同；不同的编译生成同一个 key 时也相同，包括从源码和从导入的 `.bo` 生成。
- **中间信号的名字可能随编译器版本变化。** [§5.1](#51-端口寄存器和名字) 表中 `__h`、`___d`、`__q` 后的编号由展开和后端的处理顺序决定，Prelude 或编译器改动后可能移动，电路不变。端口、模块、实例和寄存器的名字不受影响。下游脚本、约束和调试探针只引用这些名字；需要固定名字的内部信号，从端口引出，或放进有名字的子模块，通过实例端口（如 `u$y`）访问。
- **只有编译器版本变化时，才需要先把编号归一再比较。** 同一个编译器、同样的源码和选项，直接逐字节比较。编译器或随它安装的标准库（如 Prelude）换了版本，而源码和选项不变时，归一后应逐字节相同。源码或选项改动后，中间信号的编号也可能随之移动，归一只能减少审阅差异时的干扰，不能证明电路没有改变。归一的方法：

  ```bash
  norm() { sed -E 's/(__h|___d|__q)[0-9]+/\1N/g' "$1"; }
  diff <(norm old/mkTop.v) <(norm new/mkTop.v)
  ```

  把编号都换成同一个记号最简单，但前缀相同的两个信号互换角色时看不出来，例如 `out` 由接 `a__h1` 改为接 `a__h2`。更严格的做法是在每个文件内按首次出现的顺序给编号重新编排，同一个名字始终对应同一个新编号；要确认电路相同，用等价性检查工具比较两份网表。表达式名中还可能嵌着被引用变量编号的残余数字，如 `i1__h590` 在表达式名中写作 `i190`（上游 BSC 的规则只去掉编号的第一位），编号移动时它也跟着变，`norm` 抓不到，需要逐个对照。
- 编译或过滤失败时，输出目录可能只更新了一部分，须重新编译成功后再使用。
- `-u` 与上游 BSC 相同：按源码、`` `include `` 文件、依赖包和综合根自身输出文件（如 `.v`）的修改时间判断是否重编，不记录生成选项。具体化子模块的 `.v` 和 `.vlist` 随综合根一起生成，不单独检查；这些文件丢失或被改动时，须不带 `-u` 重新编译。改变 `-D` 宏定义，或 `-specialization-max-depth`、`-specialization-warn-limit`、`-remove-dollar`、`-verilog-filter` 等生成选项后，须不带 `-u` 按依赖顺序重新编译受影响的包；过滤器脚本及其依赖的文件改动后也是如此。这些选项不进入 key。
- `.bo` 和 `.ba` 分别检查格式兼容性，不提供旧格式转换。`-u` 检查直接和间接依赖的 `.bo` 格式。不兼容时有源码则按依赖顺序重编，无源码报 S0005。需要读回的 `.ba` 不兼容时也报 S0005，并保留原文件。

  ```bash
  # 在 testsuite/bsc.autoifc/specialization 下执行
  # mkShort 的独立生成深度为 2，加 -specialization-max-depth 1 重新编译应报 G0139
  bsc -verilog -u -g mkShort SpecGraph.bsv
  bsc -verilog -g mkShort -specialization-max-depth 1 SpecGraph.bsv
  ```

**只使用本次成功生成的 `<综合根>.vlist`。** 每行一个相对于清单所在目录的路径，子模块在父模块之前，每个文件只列一次。清单只包含本次编译生成的依赖，如本包 `noinline` 函数的模块。外部 IP、Classic 外部函数的 RTL、单独编译的老语法综合模块和其他包 `noinline` 函数的模块、Verilog 库和测试平台另行提供。旧文件可以留在目录中，禁止用 `*.v` 代替清单。下游工具应跟踪清单及其中的 RTL 文件。保留历史版本时，须同时保存清单和对应 RTL。

例如 `mkTop` 依赖本包的 `noinline` 函数 `plus1`，还实例化了单独编译到子目录 `sub/` 中、不含新语法子模块的老语法综合模块 `mkMid`，对应的 `mkTop.vlist` 如下。

```text
module_plus1.v
mkTop.v
```

在清单所在目录运行以下命令。

```bash
bsc -verilog -u -p +:sub -g mkTop Top.bsv &&
    iverilog -f mkTop.vlist sub/mkMid.v add_v.v testbench.v
```

## 9. 验收

按 testsuite 规范组织用例，用 [`unix.exp`](../config/unix.exp) 的编译、诊断、输出比对和仿真过程核对规则。各子目录的 `.exp` 负责执行用例。用例覆盖各节的规则，包括条件端口的各类条件（§4.5.1）、有无检查与整组连线（§4.5.2）、时钟复位为空（§4.5.3）和同名端口（§4.5.4），以及命名、跨包生成、增量编译和链接（§8），并核对 Verilog 和 Bluesim 的引脚、key 和命名。用例清单见[报告](report.md#1-验证清单)，运行环境见[附录 A](report.md#附录a-运行环境)。

## 10. 使用限制

以下限制在各节中有完整规定，这里只列要点，供集成时核对。验证依据见[报告](report.md#1-验证清单)。

| 范围 | 要点 | 规定 |
|---|---|---|
| 外部 IP | BSC 只检查已知路径。BVI 漏写 `path` 或外部顶层接回输入时，可能漏检组合环；集成时对完整 RTL 做组合环检查和时序检查 | [§7](#7-组合环检查)，[检查方法](report.md#126-外部-ip-的组合环检查) |
| 名字随 key 变化 | 默认名随 key 变化，旧文件留在目录中。下游脚本不要写死哈希名 | [§8.3](#83-命名) |
| 共享目录 | 不同的编译可以共用输出目录，有些冲突编译器不检查；并发编译时分别设置输出目录 | [§2.5 适用场景](#25-适用场景) |
| 编译失败 | 输出目录可能只更新了一部分，须重新编译成功后再使用 | [§8.4](#84-生成检查与增量编译) |
| 增量检查 | `-u` 不记录宏定义和生成选项，也不单独检查具体化子模块的文件；这些改变后不带 `-u` 重编 | [§8.4](#84-生成检查与增量编译) |
| 单独编译的模块 | 清单不含单独编译的老语法综合模块和其他包的 `noinline` 函数模块，由用户另行加入文件列表 | [§8.4](#84-生成检查与增量编译) |
| 老语法综合模块 | 实例化了新语法模块、且单独综合的老语法模块只能作为综合根，被实例化时报 G0145 | [§6.1](#61-实例化) |
| 第三方脚本 | 遍历 Bluetcl `type full` 时处理 `input`、`output` 成员；自定义 `Bits` 的结构体保留为整体位向量 | [§4.3](#43-生成的接口类型) |
| 转出原生模块 | 模块和别名都自动转出生成的接口及字段。只转出别名时，原模块仍须单独转出才能按原名调用 | [§4.3](#43-生成的接口类型) |

## 11. 兼容性与迁移

只含老语法模块的设计，生成的 RTL 与上游 BSC 相同，`bit_blast` 除外。下列差异会影响升级：

| 方面 | 变化 | 处理 |
|---|---|---|
| 中间文件 | `.bo`、`.ba` 的格式号改为 `bsc-bo-20261220-2`、`bsc-ba-20261220-2`，Prelude 新增端口原语 | 按[升级步骤](#111-升级步骤)重新编译标准库和全部包 |
| `-u` | 修改时间按亚秒精度比较；只有二进制的依赖包也检查格式 | 无须处理 |
| 新语法的识别 | 只按模块头的起始 token 识别，见 [§4.1](#41-模块头)。这些写法在老语法中本来就不合法 | 无须处理 |
| 包的 `import`、`export` | [每行最多一条](#43-生成的接口类型)，不得折行。行尾可省 `;` | 旧代码中跨行的导入或导出须合到一行，同行的多条须拆开。需要上游 BSC 兼容时保留分号 |
| 老语法模块实例化新语法模块 | 用 `assign` 驱动实例端口。这样的老语法模块单独综合时只能作为综合根，见 [§6.1](#61-实例化) | 作为测试平台或顶层使用；需要被其他模块实例化时改写为新语法 |
| `bit_blast` | 实现逻辑在 `mkX` 中，`mkXBB` 是逐位端口的包装，两者都写在 `mkX.v` 中。上游在这一版本生成 `mkXBB.v`，但其中 `mkXBB` 丢失了全部逻辑 | 引用 `mkXBB.v` 文件名的脚本改用 `mkX.v`；需要逐位端口时仍以 `mkXBB` 为顶层 |
| Bluetcl `expandPorts` | 展开后的位段按 `pack` 的位序对应，如 `Vector` 的第 0 个元素在低位。上游把它放在高位 | 依赖原输出的脚本须核对 |
| Bluetcl 查询 | `type full` 对新语法接口列出端口成员；`module ports` 等只列实际引脚 | 老语法接口的结果不变 |
| 类型错误的报告 | 约束合并改为一次合并一组重复约束，大模块的前端约快 1.4–2 倍。缺少约束的错误中，错误码、位置和条数不变；列出的约束集合等价，但先后、编译器生成的类型变量名（`a__`、`b__`）和可交换参数的写法（如 `TAdd#(2, n)` 与 `TAdd#(n, 2)`）可能与上游不同 | 照报错补上 `provisos` 的做法不变；逐字比较报错文本的脚本须更新期望 |
| 诊断 | 新增 G0129–G0141、G0143、G0145–G0150、P0225–P0230、T0159–T0163，含义见[诊断码](#112-诊断码)。`Flipped` 用于非组合接口时沿用上游的约束错误 T0031 | 无须处理。按码降级或屏蔽时按[诊断码](#112-诊断码)选择 |

### 11.1 升级步骤

[包和展开文件](impl.md#81-当前文件头)分别检查兼容性。`bsc -v` 显示相同版本时，文件格式仍可能不同。

1. 统一 `bsc`、Bluesim、`bluetcl` 和读回工具的版本。从源码重建标准库（含 `StreamIO`）和依赖库。检查 `BLUESPECDIR`、源码目录及搜索路径。单独更换 `-bdir` 仍可能读到旧包。
2. 格式检查的规则见 [§8.4](#84-生成检查与增量编译)：`-u` 会重编有源码的包，只有旧二进制的依赖要换新版库或提供源码；旧的 `.ba` 重新生成即可。Bluetcl 加载模块还会读取相应的包。
3. 不带 `-u` 重新生成 RTL 和 `.vlist`。手写的外部 IP 单独提供。

同名异型端口的互斥检查（P0227）在解析声明时执行。若依赖库沿用检查加入前的 `.bo`，即使文件格式兼容，也要从源码重编该库或换用重编后的包。`output reg` 的内部信号重名检查（G0150）在生成 Verilog 时执行，`-u` 跳过生成时不会检查已有 RTL。

### 11.2 诊断码

新语法的解析和类型诊断按含义分码：

| 码 | 含义 |
|---|---|
| P0225 | 端口和模块的声明错误：端口列表写法、参数写在模块名之后、`inout`、带端口的模块不在包顶层、模块体外的 `reg`、端口重复声明或被遮蔽，`no_default_reset` 的模块中给 `output reg` 或 `reg` 写了初值 |
| P0226 | 端口驱动的写法错误：用 `=` 或 `<=` 写端口、`assign` 写在模块体外或指向变量、驱动本模块 `input`、端口用 `<-` 绑定、`<>` 写在模块体外、`output reg` 用 `<>` 连接 |
| P0227 | 条件端口的声明错误（§4.5）。条件引用端口、同名端口方向不同、同名异型声明未分处互斥的 `if` / `else` 分支、选择类型的条件含值参数或不支持的运算、在条件不符处使用 |
| P0228 | 模块别名的声明错误（§8.1） |
| P0229 | 包的 `import` 或 `export` 跨行，包括单独写在下一行的分号（§4.3） |
| P0230 | 同一行出现第二条包的 `import` 或 `export`，即使两条之间有分号也报错（§4.3） |
| T0159 | 端口和接口的类型错误：老语法接口作端口、不能翻转或提供的接口、端口用调用语法、`#(...)` 用法 |
| T0160 | Classic 包使用原生模块 |
| T0161 | 不同端口展开成同一个 Verilog 名，指出双方源码路径 |
| T0162 | 端口连线（`<>`）和整组操作：两端类型或方向不匹配、一端不是端口、写只读的端口、空向量方向不定 |
| T0163 | 推不出实例的类型实参 |

展开和生成阶段的诊断（W 为告警）：

| 码 | 含义 |
|---|---|
| G0129 | 同一端口的同一部分被驱动两次，指出前一次驱动的位置 |
| G0130 | 展开期使用端口值时，所用的位还没有驱动 |
| G0131（W） | 端口有未驱动的部分，未驱动的位补零 |
| G0132 | 驱动需要展开期确定的条件、下标或切片边界 |
| G0133 | 驱动值带隐式条件 |
| G0134（W） | 实例输出从未被读取，默认关闭，用 `-warn-unread-instance-output` 开启 |
| G0135 | 模块实参或端口条件不是展开期常量 |
| G0136（W） | 原生模块上的 `(* synthesize *)` 被忽略，顶层用 `-g` 指定 |
| G0137 | `-g` 指定的原生模块带有 `Clock`、`Reset` 以外的参数，须先用模块别名固定实参 |
| G0138 | 实例路径上递归地具体化了同一个 key |
| G0139 | 具体化深度超过 `-specialization-max-depth` |
| G0140（W） | 一个模块的具体化数量超过 `-specialization-warn-limit` |
| G0141 | 模块名冲突 |
| G0143 | 使用了在这组实参下不存在的条件端口 |
| G0145 | 实例化了原生模块、且单独综合的老语法模块被其他模块实例化 |
| G0146 | `setModuleName` 用法错误 |
| G0147（W） | `setModuleName` 不在具体化中，被忽略 |
| G0148 | 同一个具体化用到了不同的类型类实例来源 |
| G0149 | 加了 `no_default_clock`、没有 `CLK` 引脚的模块里，有需要默认时钟的寄存器、规则或子模块 |
| G0150 | 生成 Verilog 时，`output reg` 的内部信号与模块中的其他声明重名，不可降级为告警 |

## 12. 待定

以下功能暂不支持，原有的说明、实现和测试已删除，需要时另行设计。

- **新语法模块端口列表中的老语法子接口**，如 `interface Reg#(Bit#(8)) aux`，以及在模块体中手动实现子接口的写法（`interface f = ...;`、`interface T f; method … endinterface`）。现在写老语法子接口报 T0159。端口列表中的 `interface T f` 一律按组合接口处理，因此解析时就能转换模块体，不必等导入的类型；新语法模块也全部直接综合，不再生成包装模块。
- **双向引脚**：`inout` 端口，以及原先借助老语法子接口实现的 `Inout#(t)`。

## 13. 设计决策

每条写结论、理由和被否决的方案。规定以正文为准。

### 13.1 端口驱动用显式 `assign`

- **结论**：驱动端口写 `assign 左值 = 表达式;`。`=` 只更新变量，`<=` 写寄存器，`<>` 连接两个端口（组合接口整组连线或基本端口连线），见 [§5.2](#52-端口驱动)。
- **理由**：语句的含义在解析时就能确定，不依赖左值的类型。解析器不必推迟转换模块体，也不必在解析期间调用类型检查。`assign` 已是 BSV 的保留字，老语法的写法不受影响。
- **被否决**：`=` 的含义由左值的类型决定，左值是端口时驱动，是变量时更新。这要推迟转换所有模块体（包括老语法模块），解析期间调用类型检查，阶段依赖倒置，老语法模块在 `-dparsed` 中的模块体也变成空的。

### 13.2 读取得到最终值

- **结论**：读端口得到它最终被驱动的值，与语句的先后无关。展开期要用到的位必须已经驱动（G0130），组合环报 G0032，见 [§5.3](#53-读取)。
- **理由**：与 Verilog 的连续赋值和硬件语义一致。每一位只驱动一次，所以"读取时的值"与最终值的唯一差别是能否先读后驱动。不必追踪闭包、回调和跨包函数中的读取，删去了约 1k 行读取检查代码和 3 个原语，也不再改写老语法包和标准库中的高阶函数。
- **被否决**：严格按顺序检查读取，驱动之前读取报错，检查范围要覆盖闭包、回调、跨包调用和结果未被使用的读取。

### 13.3 参数写在模块名之前

- **结论**：`module #(类型参数) (值参数) 模块名 (端口列表)`。参数写在模块名之后报 P0225，见 [§4.1](#41-模块头)。
- **理由**：`module (`、`module #(numeric` 等起始写法在老语法中本来就不合法，解析器看到模块头的前几个 token 就能确定是新语法，老语法的解析不变。老语法中模块名之后的 `#(...)` 是模块参数，接着的括号是接口类型；新语法若沿用这个位置，要看到括号里的内容才能区分是接口类型还是端口列表。
- **被否决**：与老语法相同，参数写在模块名之后。

### 13.4 哈希命名

- **结论**：有参与具体化的参数时，默认名为 `模块名_哈希`，哈希由完整 key 算出，见 [§8.3](#83-命名)。
- **理由**：名字只由 key 决定，与实例化的先后、展开期分支、同时编译的其他综合根和输出目录中已有的文件无关，不同的编译可以共用输出目录。请求子模块时即可定名，不必等到它展开完。需要可读的名字时用模块别名或 `setModuleName`。
- **被否决**：按首次遇到的顺序编号，如 `模块名_0`、`模块名_1`。同一个文件名在不同的构建中可能对应不同的 key，为此需要文件头哈希、旧文件记录、替换前校验和暂存提交，并大改 `Depend`、`GenBin`，具体化相关代码约 1.3k 行，测试约 1.5k 行，仍不能完全防止混用。

### 13.5 RTL 名字友好

- **结论**：端口、`output reg`、用户声明的寄存器和实例在 RTL 中沿用声明名。读取端口生成的内部信号以端口名命名，如 `x_BIT_0…`，不出现实现端口用的旁路线 `x_w` 和寄存器 `cnt_reg`，见 [§5.1](#51-端口寄存器和名字)。
- **理由**：生成的 RTL 要便于阅读和调试，这是需求目标（[§2.1](#21-基本端口)）。实现上给端口的存储实例加标记，后端按端口名命名，老语法设计的内部名不变。
- **被否决**：只把旁路线实例改名为端口名，实例与端口同名，加 `-remove-dollar` 后可能撞名；所有 `wget` 都像 `_read` 一样省略，会改变老语法 RWire、BypassWire 设计的内部名，违背兼容原则；不改，只在文档中说明来源。

### 13.6 `output reg` 用默认时钟和复位

- **结论**：`output reg` 使用模块的默认时钟和复位。有初值时同步复位，没有初值时不复位，见 [§5.1](#51-端口寄存器和名字)。
- **理由**：与 `mkReg`、`mkRegU` 的默认行为一致，写法简单。需要异步复位或其他时钟、复位域时，用内部寄存器驱动普通 `output` 即可，如 `assign y = r;`。
- **被否决**：给 `output reg` 增加选择异步复位或时钟、复位域的语法。现有写法已能满足需要，新增语法违背最小修改原则。

### 13.7 不支持 Classic

- **结论**：新语法只用于 BSV。Classic（`.bs`）包实例化原生模块或写其端口时报 T0160，见 [§2.1](#21-基本端口)。
- **理由**：新语法的使用场景不涉及 Classic。Classic 属于老语法，按修改原则不支持新功能。部分支持会留下不完整的行为：可以实例化和读取，却无法驱动实例输入，写端口时还会暴露内部类型 `InputPort__`。
- **被否决**：部分支持，即允许实例化原生模块并读取输出，驱动实例输入时用 BSV 包装模块；给 Classic 增加驱动语法。

### 13.8 单根串行生成

- **结论**：一次编译按 `-g` 的次序逐个处理综合根。每个综合根从根出发深度优先，遇到子模块就递归生成，同一 key 只生成一次，见[实现](impl.md#17-单根串行生成)。
- **理由**：展开期的副作用（如 `messageM`、文件读写）、诊断的先后和冲突的报告方向都是确定的。名字由 key 决定后，生成顺序不再影响名字。父模块暂停时保留求值环境，实现简单。
- **被否决**：按内部模板表的顺序处理综合根，与命令行的次序无关；并行生成，进程内多线程会使标识符的驻留顺序和输出字节不确定，见[编译性能](report.md#23-编译性能)。

### 13.9 一遍补约束

- **结论**：原生模块的约束沿实例化关系逐层向上补，层数不限，一遍类型检查完成，见 [§4.2](#42-模块参数)。
- **理由**：类型检查按包内的顶层定义分别进行，引用方使用的是被引用定义的签名。按引用关系先检查被依赖的定义，引用方就能看到补全后的签名，一遍即可；互相递归的定义成组处理。
- **被否决**：整包多轮类型检查，每层泛型模块多一轮，最多 8 轮；超过 8 层时报含义不清的 T0030，`-continue-after-errors` 时还会重复报错。要求用户手写约束，即老语法的规则，也不采用。

### 13.10 按含义分码

- **结论**：新语法的解析和类型诊断按含义分码，如 P0225 声明错误、P0226 驱动写法错误、T0162 整组连接错误，见[诊断码](#112-诊断码)。
- **理由**：用户可以按码单独降级或屏蔽某一类诊断，测试和文档也能按码区分。
- **被否决**：沿用多义码。原先 T0159、P0225 各有二三十处产生点，含义混杂，无法单独降级或屏蔽其中一种。

### 13.11 基本端口用 `<>` 连线

- **结论**：`<>` 除了组合接口的整组连线，也连接两个整个的基本端口，方向按归属推断，见 [§5.5](#55-基本端口的连线)。整个端口对整个端口的纯连线用 `<>`，带逻辑、常量、`?` 或部分驱动用 `assign`。
- **理由**：方向规则与 SpinalHDL 的 `<>` 相同：本模块端口取声明的方向，实例端口的方向取反，再由提供值的一端驱动被驱动的一端。写连线时不必分清哪一端被驱动，两端可以互换，方向写错时报错。组合接口已用同样的规则，基本端口沿用它，连线只有一种推断方式。实现复用整组连线的叶子连接，生成的 RTL 与 `assign` 相同。
- **被否决**：
  - 一端可以是表达式或无方向的值（SpinalHDL 允许一端是无方向的信号）：BSV 没有可被驱动的线，局部变量只是值；允许后 `<>` 就成了 `assign` 的另一种写法，失去"只连端口"的含义。
  - 连接端口的一部分：部分驱动的规则（覆盖、补零、重复驱动）已由 `assign` 表达，`<>` 只连整个端口。
  - 用 `<>` 取代 `assign`：表达式、常量、`?` 和部分驱动仍需 `assign`。
  - 加入 SpinalHDL 中 Stream 的 `<<`、`>>`、`<-<` 等带方向或插入寄存器的运算符：需要时由库模块提供。

### 13.12 `import`、`export` 行尾的 `;` 可省

- **结论**　包的 `import`、`export` 各自写在一行内，每行合计最多一条，行尾可以省略 `;`。多个导入项或导出项可以用 `,` 分隔，见 [§4.3](#43-生成的接口类型)。
- **理由**　换行可以明确标记导入、导出的结束。行内的逗号连接同一条语句的多项，分号只结束本条语句。折行和同行多条分别给出 P0229、P0230，便于直接定位。§4.1 端口声明之间可省的逗号不看换行。
- **被否决**：
  - 按 token 判断，下一个 token 不是 `,` 或 `;` 就结束：与 §4.1 的规则一致，但同一行漏写分隔符时，错误报在后一条语句上，提示不直接。
  - 所有语句都可省 `;`：`;` 是 BSV 通用的语句结束符，大范围放开会改变老代码的报错，也扩大与上游的差异。
