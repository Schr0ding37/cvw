///////////////////////////////////////////
// xqmac8.sv
//
// Purpose: Xqmac8 8-lane signed INT8 dot-product
//          with an independent 64-bit accumulator.
//
// ISA: xqmac8 rd, rs1, rs2, rs3
// Architecture: RV64
///////////////////////////////////////////

module xqmac8 (
  input  logic [63:0] A,
  input  logic [63:0] B,
  input  logic [63:0] Accumulator,
  output logic [63:0] Result
);

  logic signed [15:0] LaneA;
  logic signed [15:0] LaneB;
  logic signed [31:0] Product;
  logic        [63:0] Sum;

  integer i;

  always_comb begin
    Sum = Accumulator;

    for (i = 0; i < 8; i = i + 1) begin
      // Extract and sign-extend each INT8 lane to 16 bits.
      LaneA = {{8{A[i*8+7]}}, A[i*8 +: 8]};
      LaneB = {{8{B[i*8+7]}}, B[i*8 +: 8]};

      // Signed INT8 x INT8 multiplication.
      Product = LaneA * LaneB;

      // Sign-extend the product and accumulate modulo 2^64.
      Sum = Sum + {{32{Product[31]}}, Product};
    end

    Result = Sum;
  end

endmodule