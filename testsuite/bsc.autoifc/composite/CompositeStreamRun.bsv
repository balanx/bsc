package CompositeStreamRun;

import CompositeStream::*;

// Exercise the same traffic as CompositeStreamTB with a separate model.
module mkStreamRun(Empty);
    Reg#(UInt#(13)) cycle <- mkReg(0);
    Reg#(Bit#(16)) rnd <- mkReg('hace1);
    Reg#(Bit#(8)) inToken <- mkReg(0);
    Reg#(Bit#(8)) headToken <- mkReg(0);
    Reg#(UInt#(2)) count <- mkReg(0);
    Reg#(Bool) hold <- mkReg(False);
    Reg#(Bool) acceptedLast <- mkReg(False);
    Reg#(UInt#(13)) transfers <- mkReg(0);
    Reg#(UInt#(13)) stalls <- mkReg(0);
    let u <- mkElastic;

    Bool valid = hold || (cycle < 4096 && (cycle < 6 || rnd[3] == 1));
    Bool ready = cycle >= 4096 || (cycle >= 6 && rnd[7] == 1);
    assign u.si.x = inToken;
    assign u.si.valid = valid;
    assign u.so.ready = ready;

    rule check;
        // A token accepted in the last cycle is still in stage one.
        Bool expectValid = (count == 2) || (count == 1 && !acceptedLast);
        Bool expectReady = (count < 2 || ready);
        Bool push = valid && expectReady;
        Bool pop = ready && expectValid;
        if (u.si.ready != expectReady || u.so.valid != expectValid ||
            (expectValid && u.so.x != headToken)) begin
            $display("FAIL %d %d %d %d %d", cycle, u.si.ready, u.so.valid, u.so.x, headToken);
            $finish(1);
        end
        if (pop) begin
            headToken <= headToken + 1;
            transfers <= transfers + 1;
        end
        if (!ready && expectValid) stalls <= stalls + 1;
        if (push) inToken <= inToken + 1;
        if (pop != push) count <= push ? count + 1 : count - 1;
        hold <= valid && !expectReady;
        acceptedLast <= push;
        rnd <= {rnd[14:0], rnd[15]^rnd[13]^rnd[12]^rnd[10]};
        cycle <= cycle + 1;
        if (cycle == 4100) begin
            if (count != 0 || hold)
                $display("FAIL pending %d, %d transfers, %d stalls", count, transfers, stalls);
            else $display("PASS transfers %d stalls %d", transfers, stalls);
            $finish(0);
        end
    endrule
endmodule

endpackage
