namespace import ::Bluetcl::*
flags set [expr {"-sim" in $argv ? "-sim" : "-verilog"}]
bpackage load NativePortTypes
module load mkNativePorts

proc members {ifc} {
    return [lindex [lsearch -inline -index 0 -exact [type full $ifc] members] 1]
}
proc firsts {items} {
    set result [list]
    foreach item $items { lappend result [lindex $item 0] }
    return $result
}
proc check {actual expected} {
    if {$actual ne $expected} {
        error "Expected '$expected', got '$actual'"
    }
}

set root [members MkNativePortsIfc]
check [firsts $root] {input output output interface interface}
# Native entries have a payload, a name and attributes. There is no
# placeholder argument list for a method.
foreach member [lrange $root 0 2] {
    check [llength [lindex $member 1]] 3
    check [string match *always_ready* [lindex $member 1 2]] 1
}
check [lrange [lindex $root 0 1] 0 1] {{Vector::Vector#(2, Bit#(4))} words}
check [lrange [lindex $root 1 1] 0 1] {Bit#(8) bits}
check [lrange [lindex $root 2 1] 0 1] {Bit#(8) count}
check [firsts [members Link]] {input output}
check [firsts [members [lindex $root 4 1]]] {output input}
check [firsts [members Legacy]] {method method method}
check [llength [lindex [members Legacy] 2 1]] 4

# The module queries report the physical ports with the method layout.
set fields [lindex [module ports mkNativePorts] 0 1]
check [lrange [lindex $fields 0] 0 2] {method words words}
check [lindex $fields 0 5] {args {{{name words} {port words} {size 8}}}}
check [lindex $fields 1 6] {results {{{port bits} {size 8}}}}
set pins [module porttypes mkNativePorts]
check [firsts $pins] {CLK RST_N words bits count a_0_d a_0_valid a_1_d a_1_valid b_d b_valid}
check [lsearch -inline -index 0 -exact $pins b_d] {b_d NativePortTypes::Payload}

# type full still describes both structs. Only a known encoding has offsets.
check [lindex [type full Swap] 0] Struct
check [type bitify Swap] {BASIC NativePortTypes::Swap 8 {} {}}
check [lindex [type bitify Payload] 4] {{hi Bit#(3) 3 5} {lo Bit#(5) 5 0}}
check [lindex [type bitify Frame] 0] STRUCT

# Names, hierarchy and pin types must be independent of hidden wrappers.
proc hierarchy {fields} {
    set result {}
    foreach field $fields {
        lassign $field kind name data
        if {$kind eq "interface"} {
            lappend result [list $name [hierarchy $data]]
        } else {
            lappend result [list $name $data]
        }
    }
    return $result
}
module load mkLinkParent
set child [hierarchy [lindex [module ports mkLinkPair] 0 1]]
check [firsts $child] {rx tx}
set pins [lsort [module porttypes mkLinkPair]]
check [lsearch -inline -index 0 -exact $pins rx_1_d] {rx_1_d NativePortTypes::Payload}
foreach setting {-no-tcl-show-hidden -tcl-show-hidden} {
    flags set $setting
    foreach query {ports porttypes full} {
        set inst [lsearch -index 1 -inline -exact [submodule $query mkLinkParent] mkLinkPair]
        check [lindex $inst 0] u
        if {$query eq "ports"} {
            check [hierarchy [lindex $inst 2 1]] $child
        } else {
            check [lsort [lindex $inst 2 1]] $pins
        }
    }
}
