/* SPDX-License-Identifier: Apache-2.0 */
`default_nettype none
module tt_um_luisgerardo447_vibracore_x (
    input wire [7:0] ui_in, output wire [7:0] uo_out,
    input wire [7:0] uio_in, output wire [7:0] uio_out,
    output wire [7:0] uio_oe, input wire ena, clk, rst_n
);
    // Interface: DATA, VALID, START, NEXT. Samples MSB first.
    localparam IDLE=2'd0, COLLECT=2'd1, PROCESS=2'd2, DONE=2'd3;
    localparam WAIT=4'd0, A_SUB=4'd1, A_ADD=4'd2,
               B_SUB=4'd3, B_DIFF=4'd4, PREP=4'd5,
               MULT=4'd6, ACC_LO=4'd7, ACC_HI=4'd8;
    reg [1:0] state;
    reg [3:0] work;
    reg [6:0] shift;
    reg [2:0] bit_count;
    reg [4:0] sample_count;
    reg [7:0] sample_hold, peak;
    // Exact state bound for 24 signed bytes and coefficients +/-1: 2040.
    reg [11:0] a1,a2,b1,b2;
    // Reuse factor as the recurrence scratch register.
    reg [11:0] factor;
    reg [23:0] prod;
    reg [3:0] mul_count, read_idx;
    reg [1:0] op;
    reg [6:0] latency;
    reg carry_lo;
    // Squared DFT magnitude <= 2040^2 = 4161600 (< 2^22).
    // The public 28-bit words are zero-extended; p_b is also the work accumulator.
    reg [21:0] p_a,p_b;

    wire [7:0] byte_in={shift,ui_in[0]};
    wire [7:0] abs_x=byte_in[7] ? (~byte_in+8'd1) : byte_in;
    wire [12:0] sample_ext={{5{sample_hold[7]}},sample_hold};
    wire [12:0] factor_ext={factor[11],factor};
    wire [11:0] prep_s1=op[1] ? b1 : a1;
    wire [11:0] prep_s2=op[1] ? b2 : a2;

    // One 13-bit ALU shared by both recurrences, signed multiplication,
    // and the two halves of the energy accumulator.
    reg [12:0] lhs,rhs;
    reg sub,cin;
    wire [12:0] sum=lhs+(rhs^{13{sub}})+{12'd0,cin};
    always @* begin
        lhs=13'd0; rhs=13'd0; sub=1'b0; cin=1'b0;
        case(work)
            A_SUB: begin lhs=sample_ext; rhs={a2[11],a2}; sub=1; cin=1; end
            A_ADD: begin lhs=factor_ext; rhs={a2[11],a2}; end
            B_SUB: begin lhs=sample_ext; rhs={b2[11],b2}; sub=1; cin=1; end
            B_DIFF: begin lhs=factor_ext; rhs={b2[11],b2}; sub=1; cin=1; end
            PREP: begin
                lhs={prep_s2[11],prep_s2}; rhs={prep_s1[11],prep_s1};
                sub=!op[1]; cin=!op[1];
            end
            MULT: begin
                lhs={prod[23],prod[23:12]};
                rhs=prod[0] ? factor_ext : 13'd0;
                sub=prod[0] && (mul_count==4'd11);
                cin=sub;
            end
            ACC_LO: begin lhs={1'b0,p_b[11:0]}; rhs={1'b0,prod[11:0]}; end
            ACC_HI: begin lhs={3'd0,p_b[21:12]}; rhs={3'd0,prod[21:12]}; cin=carry_lo; end
            default: begin end
        endcase
    end
    wire ready=(state==COLLECT);
    wire done=(state==DONE);
    wire alarm=done && ((|p_a[21:14]) || (|p_b[21:14]));
    wire dom=done && (p_b>p_a);
    reg [3:0] nibble;
    always @* begin
        nibble=4'd0;
        if(done) begin
            case(read_idx)
                4'd0: nibble=p_a[3:0]; 4'd1: nibble=p_a[7:4];
                4'd2: nibble=p_a[11:8]; 4'd3: nibble=p_a[15:12];
                4'd4: nibble=p_a[19:16]; 4'd5: nibble={2'b00,p_a[21:20]};
                4'd7: nibble=p_b[3:0]; 4'd8: nibble=p_b[7:4];
                4'd9: nibble=p_b[11:8]; 4'd10: nibble=p_b[15:12];
                4'd11: nibble=p_b[19:16]; 4'd12: nibble={2'b00,p_b[21:20]};
                4'd14: nibble=peak[3:0]; 4'd15: nibble=peak[7:4];
                default: nibble=4'd0;
            endcase
        end
    end
    assign uo_out={dom,alarm,done,ready,nibble};
    assign uio_out=8'd0;
    assign uio_oe=8'd0;
    wire _unused=&{ena,uio_in,ui_in[7:4],1'b0};

    always @(posedge clk) begin
        if(!rst_n || ui_in[2]) begin
            state<=!rst_n ? IDLE : COLLECT;
            work<=WAIT; shift<=0; bit_count<=0; sample_count<=0;
            a1<=0; a2<=0; b1<=0; b2<=0; peak<=0;
            read_idx<=0; latency<=0; op<=0;
            // Scratch and result registers are initialized before use and
            // are not observable until DONE. No reset muxes needed for them.
        end else begin
            if(state==COLLECT && ui_in[1]) begin
                shift<=byte_in[6:0];
                if(bit_count==3'd7) begin
                    bit_count<=0;
                    sample_hold<=byte_in;
                    if(abs_x>peak) peak<=abs_x;
                    work<=A_SUB;
                    if(sample_count==5'd23) begin
                        state<=PROCESS; latency<=0;
                    end else sample_count<=sample_count+1'b1;
                end else bit_count<=bit_count+1'b1;
            end
            if(state==PROCESS) begin
                latency<=latency+1'b1;
                if(latency==7'd83) begin state<=DONE; read_idx<=0; end
            end
            if(state==DONE && ui_in[3]) read_idx<=read_idx+1'b1;

            case(work)
                WAIT: begin end
                // Four cycles fit between successive eight-bit samples.
                A_SUB: begin factor<=sum[11:0]; a2<=a1; work<=A_ADD; end
                A_ADD: begin a1<=sum[11:0]; work<=B_SUB; end
                B_SUB: begin factor<=sum[11:0]; b2<=b1; work<=B_DIFF; end
                B_DIFF: begin
                    b1<=sum[11:0];
                    if(state==PROCESS) begin op<=0; work<=PREP; end
                    else work<=WAIT;
                end
                // P=s1^2+s2*(s2-c*s1). Four signed products total.
                PREP: begin
                    factor<=op[0] ? sum[11:0] : prep_s1;
                    prod<={12'd0,(op[0] ? prep_s2 : prep_s1)};
                    mul_count<=0; work<=MULT;
                end
                MULT: begin
                    // Signed shift-right multiply: final multiplier bit has negative weight.
                    prod<={sum,prod[11:1]};
                    if(mul_count==4'd11) work<=ACC_LO;
                    else mul_count<=mul_count+1'b1;
                end
                ACC_LO: begin
                    if(!op[0]) begin
                        p_b<=prod[21:0]; op<=op+1'b1; work<=PREP;
                    end else begin
                        p_b[11:0]<=sum[11:0]; carry_lo<=sum[12]; work<=ACC_HI;
                    end
                end
                ACC_HI: begin
                    p_b[21:12]<=sum[9:0];
                    if(op==2'd1) begin
                        p_a<={sum[9:0],p_b[11:0]};
                        op<=2'd2; work<=PREP;
                    end else work<=WAIT;
                end
                default: work<=WAIT;
            endcase
        end
    end
endmodule
`default_nettype wire
