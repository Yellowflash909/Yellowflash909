// In-order IF/ID/EX/MEM/WB. Synchronous active-high reset.
// Instruction and data ports complete on valid response at a rising edge.
module core #(parameter PREDICT=1)(
 input clk,reset,input [31:0] ins,input iready,
 output reg [31:0] pc,output reg request,output reg [31:0] addr,wdata,
 output reg [3:0] mask,input ready,input [31:0] rdata,
 output reg halted,output reg [31:0] cycles,retired,branches,misses);
 reg [31:0] rf[0:31];
 reg vd,vx,vm,vw;
 reg [31:0] id,dp,dnext,ix,xp,xnext,xa,xb;
 reg [4:0] md,wd;
 reg [31:0] wb;
 reg [2:0] mf;
 reg load,stop_m,stop_w;
 reg [1:0] history[0:15];
 reg [31:0] target[0:15],tag[0:15];
 wire [3:0] fi=pc[5:2],xi=xp[5:2];
 wire [31:0] prediction=PREDICT && tag[fi]==pc && history[fi][1] ? target[fi] : pc+4;
 wire [4:0] s=id[19:15],t=id[24:20],rs=ix[19:15],rt=ix[24:20];
 wire [31:0] a=(vm && md!=0 && md==rs) ? addr :
               (vw && wd!=0 && wd==rs) ? wb : xa;
 wire [31:0] b=(vm && md!=0 && md==rt) ? addr :
               (vw && wd!=0 && wd==rt) ? wb : xb;
 wire [6:0] op=ix[6:0];
 wire [2:0] f=ix[14:12];
 wire [31:0] imm={{20{ix[31]}},ix[31:20]};
 wire [31:0] simm={{20{ix[31]}},ix[31:25],ix[11:7]};
 wire [31:0] off={{19{ix[31]}},ix[31],ix[7],ix[30:25],ix[11:8],1'b0};
 wire [31:0] jump={{11{ix[31]}},ix[31],ix[19:12],ix[20],ix[30:21],1'b0};
 wire [31:0] rhs=op==7'h13 ? imm : b;
 wire is_m=op==7'h33 && ix[31:25]==1;
 wire is_load=op==3,is_store=op==7'h23,branch=op==7'h63;
 wire [4:0] dest=ix[11:7];
 wire memwait=request && !ready;
 wire divop=vx && is_m && f[2];
 wire done;
 wire [31:0] quotient;
 divider udiv(clk,reset,divop && !memwait,!f[0],f[1],a,b,done,quotient);
 wire signed [32:0] ma={f!=3 && a[31],a},mb={f==1 && b[31],b};
 wire signed [65:0] product=ma*mb;
 reg [31:0] y,next_pc;
 reg writes,stop,taken;
 reg [3:0] strobes;
 always @* begin
   y=0; next_pc=xp+4; writes=1; stop=0; taken=0; strobes=0;
   case(op)
    7'h37: y={ix[31:12],12'b0};
    7'h17: y=xp+{ix[31:12],12'b0};
    7'h6f: begin y=xp+4; next_pc=xp+jump; end
    7'h67: begin y=xp+4; next_pc=(a+imm)&32'hfffffffe; stop=f!=0; end
    7'h63: begin
      writes=0;
      case(f)
       0:taken=a==b; 1:taken=a!=b;
       4:taken=$signed(a)<$signed(b); 5:taken=$signed(a)>=$signed(b);
       6:taken=a<b; 7:taken=a>=b;
       default:stop=1;
      endcase
      if(taken) next_pc=xp+off;
    end
    3,7'h23: begin
      writes=is_load; y=a+(is_load ? imm : simm);
      case(f)
       0,4:strobes=1<<y[1:0];
       1,5:begin strobes=3<<y[1:0]; stop=y[0]; end
       2:begin strobes=15; stop=|y[1:0]; end
       default:stop=1;
      endcase
      if(is_store && f[2]) stop=1;
    end
    7'h13,7'h33: begin
      if(is_m) begin
        case(f)
         0:y=product[31:0]; 1,2,3:y=product[63:32];
         default:y=quotient;
        endcase
      end else begin
        if(op==7'h33 || f==1 || f==5)
          stop=ix[31:25]!=0 && !(ix[31:25]==32 && (f==5 || (op==7'h33 && f==0)));
        case(f)
         0:y=op==7'h33 && ix[30] ? a-b : a+rhs;
         1:y=a<<rhs[4:0]; 2:y=$signed(a)<$signed(rhs); 3:y=a<rhs;
         4:y=a^rhs;
         5:if(ix[30]) y=$signed(a)>>>rhs[4:0]; else y=a>>rhs[4:0];
         6:y=a|rhs; 7:y=a&rhs;
        endcase
      end
    end
    7'h0f: begin writes=0; stop=f!=0; end
    7'h73: begin
      stop=1;
      if(f==2 && rs==0) case(ix[31:20])
        12'hc00:begin y=cycles; stop=0; end
        12'hc02:begin y=retired; stop=0; end
      endcase
    end
    default:stop=1;
   endcase
   if(|next_pc[1:0]) stop=1;
 end
 wire [31:0] shifted=rdata>>(8*addr[1:0]);
 reg [31:0] loaded;
 always @* case(mf)
   0:loaded={{24{shifted[7]}},shifted[7:0]};
   1:loaded={{16{shifted[15]}},shifted[15:0]};
   4:loaded={24'b0,shifted[7:0]};
   5:loaded={16'b0,shifted[15:0]};
   default:loaded=shifted;
 endcase
 wire interlock=vx && is_load && dest!=0 && vd && (dest==s || dest==t);
 integer k;
 always @(posedge clk) begin
   if(reset) begin
     pc<=0; vd<=0; vx<=0; vm<=0; vw<=0; request<=0; halted<=0;
     cycles<=0; retired<=0; branches<=0; misses<=0; mask<=0;
     for(k=0;k<32;k=k+1) rf[k]<=0;
     for(k=0;k<16;k=k+1) begin history[k]<=1; tag[k]<=1; target[k]<=0; end
   end else if(!halted) begin
     cycles<=cycles+1;
     if(vw) begin
       if(stop_w) halted<=1;
       else begin
         retired<=retired+1;
         if(wd!=0) rf[wd]<=wb;
       end
     end
     vw<=0;
     // Preserve bypassed operands while an older transfer blocks progress.
     xa<=a; xb<=b;
     if(!memwait) begin
       vw<=vm; wd<=md; wb<=load ? loaded : addr; stop_w<=stop_m;
       vm<=0; request<=0;
       if(!divop || done) begin
         vm<=vx; addr<=y; md<=writes && !stop ? dest : 0; stop_m<=stop;
         load<=is_load; mf<=f; request<=vx && !stop && (is_load || is_store);
         mask<=is_store ? strobes : 0; wdata<=b<<(8*y[1:0]);
         if(vx && branch && !stop) begin
           branches<=branches+1; tag[xi]<=xp; target[xi]<=xp+off;
           if(next_pc!=xnext) misses<=misses+1;
           if(taken && history[xi]!=3) history[xi]<=history[xi]+1;
           if(!taken && history[xi]!=0) history[xi]<=history[xi]-1;
         end
         if((vm && stop_m) || (vw && stop_w) || (vx && (stop || next_pc!=xnext))) begin
           vd<=0; vx<=0; pc<=next_pc;
         end else if(interlock) vx<=0;
         else begin
           vx<=vd; ix<=id; xp<=dp; xnext<=dnext;
           xa<=vw && wd!=0 && wd==s ? wb : rf[s];
           xb<=vw && wd!=0 && wd==t ? wb : rf[t];
           vd<=iready; id<=ins; dp<=pc; dnext<=prediction;
           if(iready) pc<=prediction;
         end
       end
     end
   end
 end
endmodule
