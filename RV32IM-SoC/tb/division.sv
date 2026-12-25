`timescale 1ns/1ps
module division;
 reg clk=0,reset=1,start=0,sgn,rem_op;
 reg [31:0] a,b,expected;
 wire done;
 wire [31:0] result;
 divider dut(clk,reset,start,sgn,rem_op,a,b,done,result);
 always #5 clk=~clk;
 integer seed=93,i,j;
 initial begin
   repeat(2) @(negedge clk);reset=0;
   for(i=0;i<1024;i=i+1) begin
     a=$random(seed);b=$random(seed);
     if(i==0) begin a=32'h80000000;b='1;end
     if(i%32==1) b=0;
     for(j=0;j<4;j=j+1) begin
       {sgn,rem_op}=j;
       if(b==0) expected=rem_op ? a : 32'hffffffff;
       else if(sgn) begin
         if(rem_op) expected=$signed(a)%$signed(b);
         else expected=$signed(a)/$signed(b);
       end else expected=rem_op ? a%b : a/b;
       start=1; @(negedge clk); start=0;
       repeat(32) @(negedge clk);
       if(done!==1 || result!==expected) $fatal(1,"bad division %h %h mode %d",a,b,j);
       @(negedge clk);
     end
   end
   $display("PASS 4096 full-width divide/remainder cases");
   $finish;
 end
endmodule
