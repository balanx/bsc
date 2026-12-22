module CompositeDomainsTB;
    reg clk, clk2, rst_n, rst2_n;
    reg [7:0] x;
    reg valid, ready;
    wire [7:0] dataOut;
    wire outValid, inReady;
    integer i;

    mkDomainParent dut(.CLK(clk), .CLK_c2(clk2), .RST_N(rst_n), .RST_N_r2(rst2_n),
                       .x(x), .valid(valid), .ready(ready), .dataOut(dataOut),
                       .outValid(outValid), .inReady(inReady));

    initial begin
        clk = 0; clk2 = 0; rst_n = 0; rst2_n = 0;
        #1 clk = 1; clk2 = 1;
        #1 clk = 0; clk2 = 0; rst_n = 1; rst2_n = 1;
        repeat (2) begin
            #1 clk2 = 1;
            #1 clk2 = 0;
        end
        for (i=0; i<1024; i=i+1) begin
            {ready,valid,x} = i[9:0];
            #1;
            if (dataOut !== x+8'd1 || outValid !== valid || inReady !== ready)
                $fatal(1,"vector lane at %d",i);
        end
        $display("PASS CompositeDomainsTB");
    end
endmodule
