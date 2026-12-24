//+------------------------------------------------------------------+
//| PnLBoardReporter.mq5  v1.20                                      |
//| Sends account numbers and closed-deal history to your own        |
//| PnL Board server. Read-only: it has no trading functions.        |
//| Attach to one chart of each account.                             |
//| Allow WebRequest for the InpUrl address in MT5 options.          |
//+------------------------------------------------------------------+
#property strict
#property version   "1.20"
#property description "PnL Board Reporter"

input string InpUrl         = "http://127.0.0.1:8765";   // Server address
input string InpToken       = "CHANGE_ME";               // Token (same as server)
input string InpName        = "";                        // Name shown in the app (empty = login number)
input int    InpTimeoutMs   = 4000;                      // WebRequest timeout ms
input bool   InpShowDash    = true;                      // Show dashboard on chart
input int    InpDashX       = 0;                         // Dashboard X distance
input int    InpDashY       = 0;                         // Dashboard Y distance
input int    InpDashFontSize= 9;                         // Dashboard font size

#define PFX "DRP_"
string   g_status   = "Starting";
color    g_statusClr= clrWhite;
int      g_lastTotal= -1;
datetime g_lastFull = 0;
int      g_dealsSent= 0;
datetime g_lastSnap = 0;
datetime g_lastHist = 0;
int      g_tick     = 0;
bool     g_force    = true;
string   g_url="";
int      g_bn=0, g_sn=0;                 // open buy / sell positions
double   g_bl=0, g_sl=0, g_bp=0, g_sp=0; // open buy / sell lots and floating P&L

color C_BG=C'16,20,27', C_ZEB=C'21,26,35', C_BD=C'48,58,74', C_SEC=C'29,39,53', C_TITLE=C'20,78,150';
color C_ACC=C'104,176,255', C_LAB=C'140,153,171', C_VAL=C'234,239,245';
color C_GRN=C'48,209,120', C_RED=C'255,92,92', C_AMB=C'255,196,61';

//------------------------------------------------------------------
string AccName(){ return StringLen(InpName)>0 ? InpName : (string)AccountInfoInteger(ACCOUNT_LOGIN); }
string Clean(string s){ StringReplace(s,"|","/"); StringReplace(s,"\n"," "); StringReplace(s,"\r"," "); return s; }

int Post(string path,string body,string &resp)
{
   char post[], res[]; string rh;
   int n = StringToCharArray(body,post,0,StringLen(body),CP_UTF8);
   ArrayResize(post,n);
   ResetLastError();
   int code = WebRequest("POST",g_url+path+"?k="+InpToken,"Content-Type: text/plain\r\n",InpTimeoutMs,post,res,rh);
   resp = CharArrayToString(res,0,-1,CP_UTF8);
   return code;
}

void SetStatus(string s,color c){ g_status=s; g_statusClr=c; }

void ScanPositions()
{
   g_bn=0; g_sn=0; g_bl=0; g_sl=0; g_bp=0; g_sp=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong t=PositionGetTicket(i);
      if(t==0) continue;
      double v=PositionGetDouble(POSITION_VOLUME);
      double pl=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY){ g_bn++; g_bl+=v; g_bp+=pl; }
      else { g_sn++; g_sl+=v; g_sp+=pl; }
   }
}

bool SendSnapshot()
{
   ScanPositions();
   string body = (string)AccountInfoInteger(ACCOUNT_LOGIN)+"|"+Clean(AccName())+"|"+Clean(AccountInfoString(ACCOUNT_SERVER))+"|"
               + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2)+"|"
               + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2)+"|"
               + DoubleToString(AccountInfoDouble(ACCOUNT_PROFIT),2)+"|"
               + (string)PositionsTotal()+"|"+Clean(AccountInfoString(ACCOUNT_CURRENCY))+"|"
               + (string)g_bn+"|"+(string)g_sn+"|"
               + DoubleToString(g_bl,2)+"|"+DoubleToString(g_sl,2)+"|"
               + DoubleToString(g_bp,2)+"|"+DoubleToString(g_sp,2)+"|"
               + DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_LEVEL),2)+"|"
               + DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_FREE),2);
   // broker server time minus UTC, rounded to 15 minutes (sent only while connected, so it stays correct)
   if(TerminalInfoInteger(TERMINAL_CONNECTED))
      body += "|"+(string)(long)(MathRound((double)(TimeTradeServer()-TimeGMT())/900.0)*900);
   string r; int code = Post("/acct",body,r);
   if(code==200){ g_lastSnap=TimeCurrent(); SetStatus("Connected",C_GRN); return true; }
   if(code==-1) SetStatus("WebRequest error "+(string)GetLastError()+" (allow URL)",C_RED);
   else if(code==403) SetStatus("Wrong token (403)",C_RED);
   else SetStatus("HTTP "+(string)code,C_RED);
   return false;
}

bool PostDeals(string body)
{
   string r; int code = Post("/deals",body,r);
   return (code==200);
}

// all=true: whole account history; false: last 7 days
bool SendDeals(bool all)
{
   if(!HistorySelect(0,TimeCurrent()+86400)) return false;
   int total = HistoryDealsTotal();
   ulong    inPos[]; double inPrice[]; datetime inTime[]; double inCost[], inVol[];
   int ni=0;
   ArrayResize(inPos,total); ArrayResize(inPrice,total); ArrayResize(inTime,total); ArrayResize(inCost,total); ArrayResize(inVol,total);
   for(int i=0;i<total;i++)
   {
      ulong t = HistoryDealGetTicket(i);
      if(t==0) continue;
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(t,DEAL_ENTRY)==DEAL_ENTRY_IN)
      {
         inPos[ni]   = (ulong)HistoryDealGetInteger(t,DEAL_POSITION_ID);
         inPrice[ni] = HistoryDealGetDouble(t,DEAL_PRICE);
         inTime[ni]  = (datetime)HistoryDealGetInteger(t,DEAL_TIME);
         inCost[ni]  = HistoryDealGetDouble(t,DEAL_COMMISSION)+HistoryDealGetDouble(t,DEAL_FEE);
         inVol[ni]   = HistoryDealGetDouble(t,DEAL_VOLUME);
         ni++;
      }
   }
   datetime from = all ? 0 : TimeCurrent()-7*86400;
   string head = "login="+(string)AccountInfoInteger(ACCOUNT_LOGIN)+"\n";
   string body = head; int cnt=0, sent=0; bool ok=true;
   for(int i=0;i<total;i++)
   {
      ulong t = HistoryDealGetTicket(i);
      if(t==0) continue;
      ENUM_DEAL_ENTRY en = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(t,DEAL_ENTRY);
      if(en!=DEAL_ENTRY_OUT && en!=DEAL_ENTRY_INOUT && en!=DEAL_ENTRY_OUT_BY) continue;
      ENUM_DEAL_TYPE ty = (ENUM_DEAL_TYPE)HistoryDealGetInteger(t,DEAL_TYPE);
      if(ty!=DEAL_TYPE_BUY && ty!=DEAL_TYPE_SELL) continue;
      datetime ct = (datetime)HistoryDealGetInteger(t,DEAL_TIME);
      if(ct<from) continue;
      ulong pid = (ulong)HistoryDealGetInteger(t,DEAL_POSITION_ID);
      double cp = HistoryDealGetDouble(t,DEAL_PRICE);
      double op = cp; datetime ot = ct;
      double cost=0, vin=0; bool found=false;
      for(int k=ni-1;k>=0;k--) if(inPos[k]==pid)
      {
         if(!found){ op=inPrice[k]; ot=inTime[k]; found=true; }
         cost+=inCost[k]; vin+=inVol[k];
      }
      string side = (ty==DEAL_TYPE_SELL) ? "BUY" : "SELL";   // closing deal is opposite of the position
      double net = HistoryDealGetDouble(t,DEAL_PROFIT)+HistoryDealGetDouble(t,DEAL_COMMISSION)
                 + HistoryDealGetDouble(t,DEAL_SWAP)+HistoryDealGetDouble(t,DEAL_FEE);
      // some brokers charge commission when the trade opens: add the closed share of it
      if(vin>0) net += cost*MathMin(1.0,HistoryDealGetDouble(t,DEAL_VOLUME)/vin);
      body += (string)t+"|"+(string)(long)ct+"|"+Clean(HistoryDealGetString(t,DEAL_SYMBOL))+"|"+side+"|"
            + DoubleToString(HistoryDealGetDouble(t,DEAL_VOLUME),2)+"|"
            + DoubleToString(op,5)+"|"+DoubleToString(cp,5)+"|"+(string)(long)ot+"|"+DoubleToString(net,2)+"\n";
      cnt++;
      if(cnt==100){ if(PostDeals(body)) sent+=cnt; else ok=false; body=head; cnt=0; }
   }
   if(cnt>0){ if(PostDeals(body)) sent+=cnt; else ok=false; }
   if(ok){ g_dealsSent=sent; g_lastHist=TimeCurrent(); if(all) g_lastFull=TimeCurrent(); }
   else SetStatus("History send failed",C_AMB);
   return ok;
}

//------------------------------------------------------------------
//  Dashboard (standard EA dashboard style)
//------------------------------------------------------------------
double g_sc=1.0; int g_fs=9;
void Rect(string n,int x,int y,int w,int h,color bg,color bd)
{
   n=PFX+n;
   if(ObjectFind(0,n)<0)
   {
      ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,n,OBJPROP_BACK,false);
      ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   }
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);     ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);  ObjectSetInteger(0,n,OBJPROP_COLOR,bd);
}
void Txt(string n,int x,int y,string t,color c,string font,int sz,ENUM_ANCHOR_POINT a)
{
   n=PFX+n;
   if(ObjectFind(0,n)<0)
   {
      ObjectCreate(0,n,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,n,OBJPROP_BACK,false);
   }
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,a);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString(0,n,OBJPROP_TEXT,t); ObjectSetString(0,n,OBJPROP_FONT,font);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,sz); ObjectSetInteger(0,n,OBJPROP_COLOR,c);
}
int g_y, g_row, g_x0, g_w, g_pad;
void Section(string t)
{
   int h=(int)(22*g_sc);
   Rect("s"+(string)g_row,g_x0,g_y,g_w,h,C_SEC,C_SEC);
   Rect("a"+(string)g_row,g_x0,g_y,(int)(3*g_sc),h,C_ACC,C_ACC);
   Txt("st"+(string)g_row,g_x0+g_pad,g_y+h/2,t,C_ACC,"Arial Bold",g_fs,ANCHOR_LEFT);
   g_y+=h; g_row++;
}
int g_zeb=0;
void Row(string l,string v,color vc)
{
   int h=(int)(18*g_sc);
   if(g_zeb%2==1) Rect("r"+(string)g_row,g_x0+1,g_y,g_w-2,h,C_ZEB,C_ZEB); else Rect("r"+(string)g_row,g_x0+1,g_y,g_w-2,h,C_BG,C_BG);
   Txt("l"+(string)g_row,g_x0+g_pad,g_y+h/2,l,C_LAB,"Consolas",g_fs,ANCHOR_LEFT);
   Txt("v"+(string)g_row,g_x0+g_w-g_pad,g_y+h/2,v,vc,"Consolas",g_fs,ANCHOR_RIGHT);
   g_y+=h; g_row++; g_zeb++;
}
void Gap(){ g_y+=(int)(6*g_sc); g_zeb=0; }
color PN(double v){ return v>0?C_GRN:(v<0?C_RED:C_VAL); }

void DrawDash()
{
   if(!InpShowDash) return;
   g_fs=InpDashFontSize; if(g_fs<6) g_fs=6;
   g_sc=(TerminalInfoInteger(TERMINAL_SCREEN_DPI)/96.0)*g_fs/9.0;
   g_x0=InpDashX; g_y=InpDashY; g_w=(int)(340*g_sc); g_pad=(int)(10*g_sc); g_row=0; g_zeb=0;
   int th=(int)(28*g_sc);
   // panel background first (z-order)
   Rect("bg",g_x0,g_y,g_w,(int)(380*g_sc),C_BG,C_BD);
   Rect("tb",g_x0+1,g_y+1,g_w-2,th,C_TITLE,C_TITLE);
   Txt("tt",g_x0+g_pad,g_y+1+th/2,"PNL BOARD REPORTER v1.20",clrWhite,"Arial Bold",g_fs+2,ANCHOR_LEFT);
   g_y+=th+(int)(4*g_sc);
   Section("STATUS");
   Row("Server",g_status,g_statusClr);
   Row("Last snapshot",g_lastSnap>0?TimeToString(g_lastSnap,TIME_SECONDS):"-",C_VAL);
   Row("History sent",(string)g_dealsSent+" deals",C_VAL);
   Row("Last history sync",g_lastHist>0?TimeToString(g_lastHist,TIME_SECONDS):"-",C_VAL);
   Row("Server time",TimeToString(TimeCurrent(),TIME_SECONDS),C_VAL);
   Gap();
   Section("ACCOUNT");
   Row("Name",AccName(),C_VAL);
   Row("Login",(string)AccountInfoInteger(ACCOUNT_LOGIN),C_VAL);
   Row("Currency",AccountInfoString(ACCOUNT_CURRENCY),C_VAL);
   Row("Balance",DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),C_VAL);
   Row("Equity",DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2),C_VAL);
   Row("Floating P&L",DoubleToString(AccountInfoDouble(ACCOUNT_PROFIT),2),PN(AccountInfoDouble(ACCOUNT_PROFIT)));
   Row("Open positions",(string)PositionsTotal(),C_VAL);
   Row("Buy / Sell trades",(string)g_bn+" / "+(string)g_sn,C_VAL);
   Row("Buy / Sell lots",DoubleToString(g_bl,2)+" / "+DoubleToString(g_sl,2),C_VAL);
   Row("Buy / Sell floating",DoubleToString(g_bp,2)+" / "+DoubleToString(g_sp,2),C_VAL);
   // shrink background to content
   ObjectSetInteger(0,PFX+"bg",OBJPROP_YSIZE,g_y-InpDashY+(int)(3*g_sc));
   ChartRedraw(0);
}

//------------------------------------------------------------------
int OnInit()
{
   if(StringLen(InpToken)==0 || InpToken=="CHANGE_ME"){ Alert("DashboardReporter: set InpToken"); return INIT_PARAMETERS_INCORRECT; }
   g_url=InpUrl; StringTrimRight(g_url); StringTrimLeft(g_url);
   while(StringLen(g_url)>0 && StringSubstr(g_url,StringLen(g_url)-1)=="/") g_url=StringSubstr(g_url,0,StringLen(g_url)-1);
   ChartSetInteger(0,CHART_FOREGROUND,false);
   EventSetMillisecondTimer(1000);
   g_lastTotal=-1; g_force=true; g_tick=0;
   if(MQLInfoInteger(MQL_TESTER)) return INIT_SUCCEEDED;
   OnTimer();
   return INIT_SUCCEEDED;
}
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0,PFX);
   ChartRedraw(0);
}
void OnTrade(){ g_force=true; }
void OnTick(){}

void OnTimer()
{
   if(MQLInfoInteger(MQL_TESTER)) return;
   g_tick++;
   SendSnapshot();
   if(g_force || g_tick%5==0)
   {
      g_force=false;
      if(HistorySelect(0,TimeCurrent()+86400))
      {
         int total=HistoryDealsTotal();
         bool hourly = (TimeCurrent()-g_lastFull > 3600);
         if(g_lastTotal<0 || hourly)
         {
            if(SendDeals(true)) g_lastTotal=total;
         }
         else if(total!=g_lastTotal)
         {
            if(SendDeals(false)) g_lastTotal=total;
         }
      }
   }
   DrawDash();
}
