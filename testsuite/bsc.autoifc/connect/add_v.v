// External IP for E17c. Registering the sum breaks the feedback path.
module add_v(input CLK, input RST_N, input [7:0] A, input [7:0] B, output [7:0] SUM);
`ifdef REGISTER_SUM
  reg [7:0] q;
  always @(posedge CLK) q <= A + B;
  assign SUM = q;
`else
  assign SUM = A + B;
`endif
endmodule

`ifdef EXTERNAL_FEEDBACK
module ExternalFeedback(input CLK, input RST_N, input [7:0] x, output [7:0] y);
  mkBridge u(.CLK(CLK), .RST_N(RST_N), .a(y + 8'd1), .b(x), .y(y));
endmodule
`endif
