# notes: 
#  lappend -> add hierarchy when recursing
#  concat  -> flatten out lists
#  maintain list level needs this:
#    set res [concat [list] [list $l1] [list $l2]]


package provide portUtil 1.0

package require Bluetcl
package require utils
package require types


namespace eval ::portUtil {

    namespace export createExpandedVerilogWrapper
    namespace export mergePortAndTypeInfo
    namespace export getClockRstParamPins
    namespace export createExpandedPins
    namespace export getAllPortInfo
    namespace export printMethodTypes
    namespace export listMethodInfo
    namespace export version


    # import all the functions from the utils package
    namespace import ::utils::map_
    namespace import ::utils::map
    namespace import ::utils::tail
    namespace import ::utils::ldisplay
    namespace import ::utils::filter

    # imports from type package
    namespace import ::types::getMembers
    namespace import ::types::getLength
    namespace import ::types::getWidth

    namespace import ::Bluetcl::*

    proc version {} { 
        set major_version 2
        set minor_version 0
        return "$major_version.$minor_version"
    }

    variable debug 0
    variable dbgspaces ""
    variable dbgproc [list]
    variable ports [list]
    variable types [list]

    # get first time
    proc take   { lst }     {  return [lindex $lst 0] }
    proc takeAt { lst inx } {  return [lindex $lst $inx] }

    proc dbg_indent { mess } {
        variable dbgspaces 
        variable dbgproc
        lappend dbgproc $mess
        set dbgspaces "$dbgspaces  "
    }
    proc dbg_undent { } {
        variable dbgspaces 
        variable dbgproc
        set dbgproc [lrange $dbgproc 0 end-1]
        regsub "  " $dbgspaces {} dbgspaces
    }
    
    proc dbg { mess } {
        variable debug
        variable dbgspaces 
        variable dbgproc

        if {$debug == 1} {
            set lvl [lindex $dbgproc end]
            puts "  // DBG: $dbgspaces$lvl: $mess"
        }
    }
    
    proc mapWithArgM { func lst { arg [list] } } {
        foreach item $lst {
            $func $item $arg
        }
    }
    
    proc mapWithArg { func lst { arg [list] } } {
        set res [list]
        foreach item $lst {
            lappend res [$func $item $arg]
        }
        return $res
    }
    
    proc showError { message } {
        puts "ERROR: $message"
        exit 1
    }

    ######################################################################
    proc makeRange { sz } {
        incr sz -1
        if {$sz > 0} {
            return "\[ $sz : 0 \] "
        } else {
            return "";
        }
    }

    ######################################################################
    proc getElem { index lst { errReturn "" } } {
        foreach item $lst {
            if {[take $item] == $index} {
                return [tail $item]
            }
        }
        return $errReturn
    }
    

    ######################################################################
    # Keep logical (positional port) order independent of bit order.
    # Struct fields have the same order in both. Vector element zero
    # occupies the low bits and must come last in an MSB-first concat.
    proc flattenPinList { tree {packed 0} } {
        if {[llength $tree] == 2 && [string is integer -strict [lindex $tree 1]]} {
            return [list $tree]
        }
        if {[lindex $tree 0] eq "@vector"} {
            set tree [lrange $tree 1 end]
            if {$packed} { set tree [lreverse $tree] }
        }
        set pins [list]
        foreach child $tree {
            lappend pins {*}[flattenPinList $child $packed]
        }
        return $pins
    }

    proc parsePrimary { info name } {
        # Primary {Bit#(numeric type a)} {width 4}
        # Primary {Int#(numeric type n)} {width 32} 
        # Primary {ActionValue#(type a)}
        # dbg "parsePrimary: $info / $name"
        
        set res [list]
        set sz [getWidth $info]
        if {$sz != ""} { 
            set res [list $name $sz]
            return $res
        } else {
            set res [list $name 0]
            # error "parsePrimary: no size info ($info) ????" 
        }
    }
    
    proc parseEnum { info name } {
        dbg "parseEnum: $info / $name"
        # Enum Test5::TEnum {members {ValA ValB ValC}} {width 4}
        set size [getWidth $info]
        return [list $name $size]
    }
    
    proc parseTaggedUnion { info name } {
        dbg "parseTaggedUnion: $info / $name"
        # TaggedUnion Test5::TS2 {members {{Bit#(3) X} {Bit#(4) Y} {Bit#(4) Z}}} {width 6} {position {Test5.bsv 16 5}}
        set members [getMembers $info]
        set size    [getWidth $info]

        puts "WARNING: tagged union '$name' treated as Bits\#\($size\)"
        # create this as a primary type since I don't know what else to do right now
        dbg " parseTaggedUnion size = $size"
        return [list $name $size]
        return $res
    }
    
    proc parseStruct { info name } {
        dbg "parseStruct: $info / $name"
        set sz      [getWidth   $info]
        set res [list]
        foreach member [getMembers $info] {
            set stype [take   $member]
            set sname [takeAt $member 1]
            lappend res [expandType $stype "$name\_$sname"]
        }
        return $res
    }
    
    proc parseVector { info name } {
        dbg "parseVector: $info / $name"
        set l [getLength $info]
	# use join because elem may or may not be a list
        set e [join [getElem "elem" $info]]  
        set res [list @vector]
        for {set i 0} {$i < $l} {incr i} {
            lappend res [expandType $e "$name\_$i"]
        }
        return $res
    }
    
    ######################################################################
    proc expandType { fulltype {name ""} } {
        dbg_indent "expandType"
        dbg "args = $fulltype / $name"
        
        set t [join $fulltype]
        set info [type full $t]
        
        set cmd [take $info]
        switch -glob $cmd {
            "Vector"      { set res [parseVector $info $name] }
            "Alias"       { set res [expandType [lindex $info 2] $name] }
            "Struct" {
                # Keep a custom or unknown Bits encoding intact, even if its
                # width happens to equal the sum of its field widths.
                if {[lindex [type bitify $t] 0] eq "STRUCT"} {
                    set res [parseStruct $info $name]
                } else {
                    set res [parsePrimary $info $name]
                }
            }
            "TaggedUnion" { set res [parseTaggedUnion $info $name] }
            "Enum"        { set res [parseEnum $info $name] }
            "Primary"     { set res [parsePrimary $info $name] }
            default       { showError "hit default for case statement with '$cmd'" }
        }
        
        dbg_undent
        return $res
    }
    
    
    ######################################################################
    # A logical member may have no pins (zero width), or several pins
    # (split arguments and results). Use the physical pin name for its type.
    proc typedPort { pin types } {
        set name [take [getElem port $pin]]
        if {![dict exists $types $name]} {
            error "No type for port '$name' in module porttypes"
        }
        lappend pin [list type [dict get $types $name]]
        return $pin
    }

    proc mergeTypesPorts { member port types } {
        set kind [take $member]
        set name [lindex $port 2]
        if {$kind ni {method input output} || [take $port] ne "method"} {
            error "Cannot match interface member '$member' to port '$port'"
        }
        set metadata [lrange $port 3 end]
        set inputs [take [getElem args $metadata]]
        set outputs [take [getElem results $metadata]]
        if {($kind eq "input" && [llength $outputs]) ||
            ($kind eq "output" && [llength $inputs])} {
            error "Unexpected direction for $kind '$name'"
        }

        set res [list $kind $name [lindex $port 3] [lindex $port 4]]
        set args [list]
        foreach pin $inputs {
            lappend args [typedPort $pin $types]
        }
        lappend res [list args $args]
        # Keep the logical ActionValue return type in method comments.
        # Pin expansion uses the physical payload, including split results.
        if {$kind eq "method" && [llength $outputs] == 1} {
            lappend res [list returnType [lindex $member 1 0]]
        }
        foreach pin $outputs {
            set result [typedPort $pin $types]
            lappend res [list result [take [getElem port $result]] \
                         [list type [take [getElem type $result]]] [list size [take [getElem size $result]]]]
        }
        foreach signal {enable ready} {
            set pin [take [getElem $signal $metadata]]
            if {$pin ne ""} {
                lappend res [list $signal $pin [list type Bit#(1)]]
            }
        }
        return $res
    }

    # Keep logical names separate from Verilog names. Prefixes and renames
    # affect the latter, while 'module ports' preserves the former at each
    # level of the interface and at every Vector index.
    proc mergeFields { info fields types } {
        set members [dict create]
        switch [take $info] {
            Interface {
                foreach member [getMembers $info] {
                    switch [take $member] {
                        interface { set name [lindex $member 2] }
                        input - output - method { set name [lindex $member 1 1] }
                        default { error "Unknown interface member '$member'" }
                    }
                    dict set members $name $member
                }
            }
            Vector {
                set elem [take [getElem elem $info]]
                for {set i 0} {$i < [getLength $info]} {incr i} {
                    dict set members $i [list interface $elem $i]
                }
            }
            default { error "Expected an interface or Vector, got '$info'" }
        }

        set res [list]
        foreach field $fields {
            set name [lindex $field 1]
            if {![dict exists $members $name]} {
                error "No declaration for module member '$name' in [lindex $info 1]"
            }
            set member [dict get $members $name]
            if {[take $field] eq "interface" && [take $member] eq "interface"} {
                set child [typeFullAnalysis [lindex $member 1]]
                lappend res {*}[mergeFields $child [lindex $field 2] $types]
            } else {
                lappend res [mergeTypesPorts $member $field $types]
            }
        }
        return $res
    }

    proc mergePortAndTypeInfo { package module } {
        set info [typeFullAnalysis $package]
        set types [dict create]
        foreach pair [module porttypes $module] {
            dict set types [take $pair] [lindex $pair 1]
        }
        set fields [take [getElem interface [module ports $module]]]
        return [mergeFields $info $fields $types]
    }

    # Keep the existing per-result list shape for users of the merged data.
    proc getResults { item } {
        set results [list]
        foreach field [lrange $item 2 end] {
            if {[take $field] eq "result"} { lappend results [tail $field] }
        }
        return $results
    }

    ######################################################################
    proc renamePin { pin } {
        global renameList
        set newname [getElem $pin $renameList]
        if {$newname ne ""} { return $newname }
        return $pin
    }

    # The physical result of an ActionValue already has its payload type.
    # A custom Bits encoding may not have the sum of its members' widths.
    # Keep that physical pin packed instead of truncating a concatenation.
    proc expandDataPin { direction pin metadata } {
        set size [take [getElem size $metadata]]
        set type [take [getElem type $metadata]]
        set name [renamePin $pin]
        set expanded [expandType $type $name]
        set total 0
        foreach field [flattenPinList $expanded] {
            incr total [lindex $field 1]
        }
        if {$total != $size} { set expanded [list $name $size] }
        return [list $direction [list $pin $size] [list $expanded]]
    }

    proc createExpandedPins { item } {
        set metadata [lrange $item 2 end]
        set enable [getElem "enable" $metadata]
        set ready  [getElem "ready"  $metadata]
        set args   [take [getElem "args" $metadata]]
        
        set res [list]
        
        if {$ready != ""} {
            # {ready RDY_ifcA_method2 {type Bit#(1)}}
            set pin [take $ready]
            
            set outpin [renamePin $pin]
            lappend res [list "output" [list $pin 1] [list [list $outpin 1]]]
        }
        
        if { $enable != "" } {
            # {enable EN_ifcA_method2 {type Bit#(1)}}
            set pin [take $enable]
            
            set outpin [renamePin $pin]
            lappend res [list "input" [list $pin 1]  [list [list $outpin 1]]]
        }
        
        foreach result [getResults $item] {
            lappend res [expandDataPin output [take $result] [tail $result]]
        }
        foreach arg $args {
            lappend res [expandDataPin input [take [getElem port $arg]] $arg]
        }

        # return { original expanded }
        return [list $item $res]
    }
    
    ######################################################################
    proc getClockRstParamPins  { module } {
        set modinfo  [module ports $module]
        return [take [getElem "args" $modinfo]]        
    }
    
    ######################################################################
    # this only works on merged list:
    proc listMethodInfo { item } {
        set meth   [takeAt $item 1]
        set metadata [lrange $item 2 end]
        set enable [getElem "enable" $metadata]
        set ready  [getElem "ready"  $metadata]
        
        set res [list]
        
        ########################################
        lappend res "  // ===================="
        lappend res "  // [string totitle [take $item]] = $meth"
        if {$ready != ""} {
            set type [getElem "type" $ready]
            lappend res  [format "  //   ready  => %-20s %3d   %s"  [take $ready] 1 $type]
        }
        
        ########################################
        if {$enable != ""} {
            set type [getElem "type" $enable]
            lappend res [format  "  //   enable => %-20s %3d   %s"  [take $enable] 1 $type]
        }
        
        ########################################
        foreach result [getResults $item] {
            set type [getElem returnType $metadata [getElem type $result]]
            set size [getElem "size" $result]
            if {$size == ""} { set size 0 }
            lappend res [format "  //   result => %-20s %3d   %s"  [take $result] $size $type]
        }

        ########################################
        set args [take [getElem "args" $metadata]]
        if {$args != ""} {
            foreach inp $args {
                set port [getElem "port" $inp]
                set type [getElem "type" $inp]
                set size [getElem "size" $inp]
                lappend res [format "  //   input  => %-20s %3d   %s"  $port $size $type]
            }
        }
        
        return $res
    }
    
    ######################################################################
    # change this hierarchy of pins into a verilog concat statement
    proc toVerilogConcat { pins } {
        set lst [flattenPinList $pins 1]
        set res [list]
        foreach pin $lst {
            lappend res [take $pin]
        }
        return $res
    }
    
    proc processSwitches { lst } {
        global argv argc

        ##############################
        # get rid of everything before the "--" , if it exists
        set args [list]
        foreach arg $argv {
            if {$arg == "--"} {
                set args [list]
            } else {
                lappend args $arg
            }
        }
        
        ##############################
        # set default value for switches
        foreach item $lst {
            set opt [take $item]
            global $opt
            if { [llength $item] > 1 } {
                set $opt [tail $item]
            } else {
                set $opt 0
            }
        }
        
        ##############################
        set newargs [list]
        while { [llength $args] > 0 } {
            set arg  [take $args]
            set args [tail $args]
            
            if { [regexp -line {^\-(\w+)$} $arg match sw] } {
                # command switch see if it is one in the list
                set option [getElem $sw $lst "<notfound>" ]
                if { $option == "<notfound>" } {
                    showError "illegal command line option: $sw"
                }
                
                global $sw
                if { [llength $option] == 1 } {
                    set $sw [take $args]
                    set args [tail $args]
                } else {
                    set $sw 1
                }
                
            } else {
                lappend newargs $arg
            }
        }
        set argv $newargs
        set argc [llength $newargs]
    }
    
    ######################################################################
    proc createExpandedVerilogWrapper { package module verilog } {
        
        # Pin names and types come from the elaborated module. A Verilog
        # header can be absent or formatted differently.
        if {![file exists $verilog]} {
            showError "verilog file '$verilog' doesn't exist"
        }
        set normalPortInfo     [portUtil::mergePortAndTypeInfo   $package $module ]
        set expandedPortInfo   [map portUtil::createExpandedPins $normalPortInfo]
        
        foreach i1 $expandedPortInfo {
            foreach i2 $i1 {
                foreach i3 $i2 {
                    dbg "  expandedPortInfo: $i3"
                }
            }
        }

        # map_ puts $normalPortInfo
        # create verilog wrapper file 
        # port list first 
        
        global env
        set includeFile [list]
        set lines       [list]
        
        ######################################################################
        set portlist  [list]
        set portio    [list]
        set wires     [list]
        set modport   [list]
        set includeWires [list]
        set includeRenames [list]
        set oldport [list]
        
        # this is all the extra pins not part of "methods", clocks, reset, etc
        set modulePins [portUtil::getClockRstParamPins $module]
        
        # do clock, reset, parameter pins first
        foreach pin $modulePins {
            
            switch -glob [lindex $pin 0] {
                "clock" { 
                    set name  [portUtil::getElem "osc" $pin]
                    set oname [renamePin $name]
                    
                    lappend portlist $oname 
                    lappend portio  "  input $oname;"
                    lappend modport "   .$name\( $oname \)"

                    lappend oldport        "   .$name\( $name \)"
                    lappend includeWires   "  wire   $oname;"
                    if {$oname != $name } {
                        lappend includeWires   "  wire   $name;"
                        lappend includeRenames "  assign $name = $oname;"
                    }
                }
                "reset" { 
                    set name  [portUtil::getElem "port" $pin]
                    set oname [renamePin $name]
                    
                    lappend portlist $oname 
                    lappend portio "  input $oname;"
                    lappend modport "   .$name\( $oname \)"

                    lappend oldport "   .$name\( $oname \)"
                    lappend includeWires   "  wire   $oname;"
                    if {$oname != $name } {
                        lappend includeWires   "  wire   $name;"
                        lappend includeRenames "  assign $name = $oname;"
                    }
                }
                "port" {
                    set name [take [getElem port [lrange $pin 2 end]]]
                    set size [portUtil::getElem "size" $pin]
                    set oname [renamePin $name]
                    if { $size >= 1 } { 
                        lappend portlist $oname 
                        lappend portio  "  input  [makeRange $size]$oname;"
                        lappend modport "   .$name\( $oname \)"
                        
                        lappend oldport "   .$name\( $oname \)"
                        lappend includeWires   "  wire   [makeRange $size]$oname;"
                        if {$oname != $name } {
                            lappend includeWires   "  wire   [makeRange $size]$name;"
                            lappend includeRenames "  assign $name = $oname;"
                        }
                    }
                }
                default { 
                    showError "unknown output pininfo: $pin"
                }
            }
        }
        lappend portio   ""
        
        ############################################################
        # now do method pins
        
        foreach itemx $expandedPortInfo {
            set orig [lindex $itemx 0]
            set newi [lindex $itemx 1]
            
            # add method info for documentation before wires and ports
            set i [listMethodInfo $orig] 
            set portio       [concat $portio       "\n" $i ]
            set includeWires [concat $includeWires "\n" $i ]
            
            foreach pins $newi {
                lassign $pins dir source newpins
                lassign $source oldpin oldSize
                if {$oldSize <= 0} { continue }

                set packed [filter portUtil::sizeGtZero [flattenPinList $newpins 1]]
                set names [map portUtil::renamePin [map portUtil::take $packed]]
                set newgroup [join $names ","]
                if {[llength $names] > 1} {
                    lappend modport "   .$oldpin\( { $newgroup } \)"
                } else {
                    lappend modport "   .$oldpin\( $newgroup \)"
                }
                lappend oldport "   .$oldpin\( $oldpin \)"

                set slices [dict create]
                if {$oldpin ne $newgroup} {
                    lappend includeWires "  wire   [makeRange $oldSize]$oldpin;"
                    set high [expr {$oldSize - 1}]
                    foreach field $packed {
                        lassign $field name size
                        set low [expr {$high - $size + 1}]
                        dict set slices $name "$oldpin\[$high:$low\]"
                        set high [expr {$low - 1}]
                    }
                }

                foreach field [flattenPinList $newpins] {
                    lassign $field name size
                    if {$size <= 0} { continue }
                    set oname [renamePin $name]
                    lappend portlist $oname
                    set fromComment ""
                    if {[dict exists $slices $name]} {
                        set slice [dict get $slices $name]
                        if {$dir eq "output"} {
                            lappend includeRenames "  assign $oname = $slice;"
                            set fromComment "  // $slice"
                        } else {
                            lappend includeRenames "  assign $slice = $oname;"
                        }
                    }
                    set decl "[makeRange $size]$oname;$fromComment"
                    lappend portio "  $dir  $decl"
                    if {$dir eq "output"} { lappend wires "  wire   $decl" }
                    lappend includeWires "  wire   $decl"
                }
            }
            lappend portio ""
            lappend includeWires ""
        }        
        
        ############################################################
        # help user along by making a shell rename file ?
        global makerename rename
        if {$makerename == 1} {
            if { $rename != "/dev/null" } {
                set fp [open $rename "w"]
            } else {
            set fp [open ".rename.tcl" "w"]
            }
            foreach oname $portlist {
                puts $fp "  lappend newList \[list $oname x \]"
            }
            close $fp;
        }
        
        ############################################################
        set portlist [join $portlist ",\n    "]

        lappend lines "module $module\_expanded (\n    $portlist );"
        lappend lines ""
        lappend lines [join $portio "\n"]
        lappend lines ""
        lappend lines [join $wires "\n"]
        lappend lines ""
        lappend lines "  $module _$module ( "
        lappend lines [join $modport ",\n"]
        lappend lines "  );\n"
        lappend lines "endmodule\n"
        
        ############################################################
        # add module instantiation to include file ?
        
        #         lappend includeFile "`ifndef __EXPANDPORTS_INWIRE__"
        #         lappend includeFile "`define __EXPANDPORTS_INWIRE__ reg"
        #         lappend includeFile "`endif"        
        #         lappend includeFile "`ifndef __EXPANDPORTS_OUTWIRE__"
        #         lappend includeFile "`define __EXPANDPORTS_OUTWIRE__ wire"
        #         lappend includeFile "`endif"        
        
        lappend includeFile ""
        set     includeFile [concat $includeFile $includeWires]
        lappend includeFile ""        
        lappend includeFile "`ifndef __EXPANDPORTS_NO_RENAMES__"
        set     includeFile [concat $includeFile $includeRenames]
        lappend includeFile "`endif"
        lappend includeFile ""
        lappend includeFile "`ifndef __EXPANDPORTS_DONT_CREATE_DUT__"
        lappend includeFile "  $module _$module ( "
        lappend includeFile [join $oldport ",\n"]
        lappend includeFile "  );"
        lappend includeFile "`endif"
        
        return [list $lines $includeFile]
    }
    
    proc printMethodTypes { package module } {
        set normalPortInfo  [portUtil::mergePortAndTypeInfo   $package $module]
        foreach item [map portUtil::listMethodInfo $normalPortInfo] {
            map_ puts $item
        }
    }
    
    proc getAllPortInfo { package module } {
        set normalPortInfo  [portUtil::mergePortAndTypeInfo   $package $module]
        return [map portUtil::createExpandedPins $normalPortInfo]
    }
    
    # returns true if the second element in pair is > 0
    proc sizeGtZero { elem } {
        set sz [utils::snd $elem]
        return [expr ($sz != 0)]
    }

    proc typeFullAnalysis { type } {
        set info [type full $type] 
        switch -exact [lindex $info 0] {
            "Alias" { set res [typeFullAnalysis  [lindex $info 2]] }
            default { set res $info }
        }
        return $res 
    }
}
