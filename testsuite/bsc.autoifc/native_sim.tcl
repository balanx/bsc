# Compile the hardware in each root manifest, deduplicating shared children.
proc native_sim {top modules} {
    global srcdir subdir vtest
    if {!$vtest || [auto_execok iverilog] == "" || [auto_execok vvp] == ""} { return }
    set d [file join [absolute $srcdir] $subdir]
    set sources [list [file join $d $top.sv]]
    set binary [file join $d $top.out]
    if {[catch {
        foreach m $modules {
            set f [open [file join $d $m.vlist]]
            set files [split [string trim [read $f]] "\n"]
            close $f
            foreach name $files {
                set path [file join $d $name]
                if {$path ni $sources} { lappend sources $path }
            }
        }
        exec iverilog -g2012 -s $top -o $binary {*}$sources
        exec vvp $binary
    } output] || ![string match "*PASS $top*" $output]} {
        verbose -log $output
        fail "native ports simulation $top"
    } else {
        pass "native ports simulation $top"
    }
}
