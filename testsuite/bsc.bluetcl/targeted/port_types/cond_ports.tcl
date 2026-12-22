namespace import ::Bluetcl::*
flags set -verilog
bpackage load CondPortTypes

proc check {actual expected} {
    if {$actual ne $expected} {
        error "Expected '$expected', got '$actual'"
    }
}
proc firsts {items} {
    set result [list]
    foreach item $items { lappend result [lindex $item 0] }
    return $result
}

# The default name of a specialization: the module name and the FNV-1a
# hash of its key, mixed by fmix64 (syntax.md 8.3).
proc spec_name {key} {
    set mask 0xffffffffffffffff
    set h 0xcbf29ce484222325
    binary scan [encoding convertto utf-8 $key] cu* bytes
    foreach b $bytes {
        set h [expr {(($h ^ $b) * 0x100000001b3) & $mask}]
    }
    foreach m {0xff51afd7ed558ccd 0xc4ceb9fe1a85ec53} {
        set h [expr {(($h ^ ($h >> 33)) * $m) & $mask}]
    }
    set base [lindex [split [lindex [split $key |] 0] :] end]
    return [format "%s_%016llx" $base [expr {$h ^ ($h >> 33)}]]
}
set full [spec_name {CondPortTypes::mkCondFoo|lanes=2|hasEn=True}]
set small [spec_name {CondPortTypes::mkCondFoo|lanes=0|hasEn=False}]

# A conditional port that does not exist for the actuals has no pin.
# type full still lists every port of the generated interface.
module load mkCondParent
check [firsts [module porttypes $full]] {CLK RST_N a en si_ready si_valid si_x busy y}
check [firsts [module porttypes $small]] {CLK RST_N a y}
check [llength [lindex [module ports $small] 0 1]] 2
set members [lindex [lsearch -inline -index 0 -exact [type full MkCondFooIfc] members] 1]
check [llength $members] 5

# The instance of the smaller configuration lists its two ports.
set v [lsearch -inline -index 0 -exact [submodule ports mkCondParent] v]
check [lindex $v 1] $small
check [llength [lindex $v 2 1]] 2
