`timescale 1ns/1ps
module test;
 parameter P=1,C=1;
 reg clk=0,reset=1;
 always #5 clk=~clk;
 wire halted,tx;
 wire [31:0] cycles,retired,branches,misses,hits,dm,gpio;
 soc #("program.hex",P,C,4) dut(clk,reset,halted,cycles,retired,branches,misses,hits,dm,gpio,tx);
 integer file,n;
 reg [31:0] ep,ev;
 reg [4:0] ed;
 reg blocked=0;
 reg [67:0] saved;
 reg received=0;
 reg [7:0] rx;
 integer bitno;
 initial begin
   file=$fopen("expected.txt","r");
   if($test$plusargs("waves")) begin $dumpfile("wave.vcd"); $dumpvars(0,test); end
   repeat(3) @(negedge clk);
   reset=0;
   repeat(50000) @(posedge clk);
   $fatal(1,"timeout");
 end
 initial begin
   wait(!reset); @(negedge tx);
   repeat(6) @(negedge clk);
   for(bitno=0;bitno<8;bitno=bitno+1) begin
     rx[bitno]=tx; repeat(4) @(negedge clk);
   end
   if(rx!==8'h41 || tx!==1) $fatal(1,"UART");
   received=1;
 end
 reg [31:0] mp,wp,stop_pc;
 always @(posedge clk) if(!reset) begin
   if(!dut.cpu.memwait && !dut.halted) begin mp<=dut.cpu.xp; wp<=mp; end
   if(dut.cpu.vw && dut.cpu.stop_w) stop_pc<=wp;
   if(dut.cpu.rf[0]!==0) $fatal(1,"x0");
   if(blocked && (!dut.req || saved!=={dut.address,dut.data,dut.strb})) $fatal(1,"request changed");
   blocked<=dut.req && !dut.ready; saved<={dut.address,dut.data,dut.strb};
   if(dut.cpu.vw && !dut.cpu.stop_w && !halted) begin
     n=$fscanf(file,"%h %h %h",ep,ed,ev);
     if(n!=3 || wp!==ep || dut.cpu.wd!==ed || (ed!=0 && dut.cpu.wb!==ev))
       $fatal(1,"retired %d PC %h x%d=%h expected %h x%d=%h",retired,wp,dut.cpu.wd,dut.cpu.wb,ep,ed,ev);
   end
   if(halted) begin
     if(dut.rom[stop_pc[11:2]]!==32'h00100073 || $fscanf(file,"%h",ep)==1 || gpio!==42 || !received)
       $fatal(1,"incomplete execution");
     $display("PASS P=%d C=%d cycles=%0d retired=%0d branches=%0d wrong=%0d D_hits=%0d D_misses=%0d",P,C,cycles,retired,branches,misses,hits,dm);
     $finish;
   end
 end
endmodule
