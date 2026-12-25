// Blocking write-through, no-write-allocate word cache and AXI4-Lite master.
// Cacheable data RAM starts at 0. MMIO bypasses the cache.
module data_port #(parameter CACHE=1)(
 input clk,reset,req,input [31:0] address,data,input [3:0] strb,
 output ready,output [31:0] result,output reg [31:0] hits,misses,
 output awvalid,wvalid,bready,arvalid,rready,
 input awready,wready,bvalid,arready,rvalid,input [31:0] rdata);
 reg aw,w,ar;
 reg [15:0] valid;
 reg [31:0] words[0:15];
 reg [25:0] tags[0:15];
 wire [3:0] index=address[5:2];
 wire cacheable=CACHE && address<4096;
 wire hit=cacheable && valid[index] && tags[index]==address[31:6];
 wire wr=|strb;
 assign awvalid=req && wr && !aw;
 assign wvalid=req && wr && !w;
 assign bready=req && aw && w;
 assign arvalid=req && !wr && !hit && !ar;
 assign rready=req && ar;
 assign ready=wr ? bready && bvalid : hit || (rvalid && rready);
 assign result=hit ? words[index] : rdata;
 integer i;
 always @(posedge clk) begin
   if(reset) begin valid<=0; aw<=0; w<=0; ar<=0; hits<=0; misses<=0; end
   else begin
     if(awvalid && awready) aw<=1;
     if(wvalid && wready) w<=1;
     if(arvalid && arready) ar<=1;
     if(req && ready) begin
       aw<=0; w<=0; ar<=0;
       if(cacheable && !wr) begin
         if(hit) hits<=hits+1;
         else begin
           misses<=misses+1; valid[index]<=1;
           tags[index]<=address[31:6]; words[index]<=rdata;
         end
       end
       if(wr && hit) for(i=0;i<4;i=i+1)
         if(strb[i]) words[index][8*i+:8]<=data[8*i+:8];
     end
   end
 end
endmodule

module soc #(parameter ROM="program.hex",PREDICT=1,CACHE=1,BAUD_DIV=16)(
 input clk,reset,output halted,output [31:0] cycles,retired,branches,misses,
 output [31:0] dhits,dmisses,output reg [31:0] gpio,output tx);
 reg [31:0] rom[0:1023],ram[0:1023];
 initial $readmemh(ROM,rom);
 wire [31:0] pc,address,data,result;
 wire [3:0] strb;
 wire req,ready;
 reg [15:0] valid;
 reg [31:0] line[0:15];
 reg [25:0] tag[0:15];
 wire [3:0] idx=pc[5:2];
 wire ihit=valid[idx] && tag[idx]==pc[31:6];
 wire [31:0] fetch=pc<4096 ? rom[pc[11:2]] : 0;
 always @(posedge clk)
   if(reset) valid<=0;
   else if(!ihit) begin
     valid[idx]<=1; tag[idx]<=pc[31:6]; line[idx]<=fetch;
   end
 core #(PREDICT) cpu(clk,reset,CACHE ? line[idx] : fetch,!CACHE || ihit,
   pc,req,address,data,strb,ready,result,halted,cycles,retired,branches,misses);
 wire av,wv,br,rv,rr;
 reg bv,rdv,got_a,got_w;
 reg [31:0] wa,wd,rd;
 reg [3:0] be;
 // Deliberately skew address and data acceptance to exercise backpressure.
 wire ac=!got_a && !bv && cycles[0];
 wire wc=!got_w && !bv && !cycles[0];
 wire rc=!rdv && cycles[0];
 data_port #(CACHE) bus(clk,reset,req,address,data,strb,ready,result,dhits,dmisses,
   av,wv,br,rv,rr,ac,wc,bv,rc,rdv,rd);
 // Local always-OKAY slave. Address and data remain stable until response.
 reg [9:0] serial;
 reg [3:0] bits;
 reg [31:0] ticks;
 assign tx=serial[0];
 integer j;
 always @(posedge clk) begin
   if(reset) begin
     bv<=0; rdv<=0; got_a<=0; got_w<=0; gpio<=0;
     serial<=1023; bits<=0; ticks<=0;
   end else begin
     if(bits!=0) begin
       if(ticks==0) begin
         serial<={1'b1,serial[9:1]}; bits<=bits-1; ticks<=BAUD_DIV-1;
       end else ticks<=ticks-1;
     end
     if(av && ac) begin wa<=address; got_a<=1; end
     if(wv && wc) begin wd<=data; be<=strb; got_w<=1; end
     if(got_a && got_w) begin
       got_a<=0; got_w<=0; bv<=1;
       for(j=0;j<4;j=j+1) if(be[j]) begin
         if(wa<4096) ram[wa[11:2]][8*j+:8]<=wd[8*j+:8];
         if(wa[31:2]==1024) gpio[8*j+:8]<=wd[8*j+:8];
       end
       if(wa==32'h1004 && be[0] && bits==0) begin
         serial<={1'b1,wd[7:0],1'b0}; bits<=10; ticks<=BAUD_DIV-1;
       end
     end
     if(br && bv) bv<=0;
     if(rv && rc) begin
       rdv<=1;
       case(address[31:2])
         1024:rd<=gpio;
         1025:rd<={31'b0,bits!=0};
         1026:rd<=cycles;
         default:rd<=address<4096 ? ram[address[11:2]] : 0;
       endcase
     end
     if(rr && rdv) rdv<=0;
   end
 end
endmodule
