// Restoring divider. Inputs sampled on start, result valid with done.
module divider(input clk,reset,start,sgn,rem_op,input [31:0] a,b,
               output reg done,output reg [31:0] result);
 reg [5:0] count;
 reg [31:0] q,r,d;
 reg negate,select_r;
 wire [32:0] trial={r,q[31]};
 wire fits=trial>={1'b0,d};
 wire [31:0] nr=fits ? trial-d : trial;
 wire [31:0] nq={q[30:0],fits};
 wire [31:0] last=select_r ? nr : nq;
 always @(posedge clk) begin
   done<=0;
   if(reset) count<=0;
   else if(start && count==0 && !done) begin
     count<=32; r<=0;
     q<=sgn && a[31] ? -a : a;
     d<=sgn && b[31] ? -b : b;
     negate<=sgn && (rem_op ? a[31] : ((a[31]^b[31]) && b!=0));
     select_r<=rem_op;
   end else if(count!=0) begin
     count<=count-1; q<=nq; r<=nr;
     if(count==1) begin done<=1; result<=negate ? -last : last; end
   end
 end
endmodule
