//+------------------------------------------------------------------+
//|                                               对象列表导出.mq4    |
//| 功能：把当前图表的全部对象导出为文本文件(写入 MQL4\Files 目录)。  |
//| 用法：工具箱-脚本 双击，或拖到图表上运行一次即生成。              |
//| 列：序号 类型 名称 说明 窗口 提示 [+详细属性(颜色/坐标/线型等)]   |
//+------------------------------------------------------------------+
#property strict
#property show_inputs
input string InpPrefix = "对象列表";  //输出文件名前缀
input bool   InpDetail = true;        //导出完整属性(颜色/坐标/线型等)

//---- 对象类型编号转名称：只用 MQL4 实际存在的常量，未知类型输出编号
string ObjTypeName(int t)
  {
   switch(t)
     {
      case OBJ_VLINE:            return "VLine 垂直线";
      case OBJ_HLINE:            return "HLine 水平线";
      case OBJ_TREND:            return "Trendline 趋势线";
      case OBJ_TRENDBYANGLE:     return "TrendByAngle 角度线";
      case OBJ_REGRESSION:       return "Regression 回归通道";
      case OBJ_GANNLINE:         return "GannLine 甘氏线";
      case OBJ_FIBO:             return "Fibo 斐波回撤";
      case OBJ_RECTANGLE:        return "Rectangle 矩形";
      case OBJ_ELLIPSE:          return "Ellipse 椭圆";
      case OBJ_TRIANGLE:         return "Triangle 三角形";
      case OBJ_CHANNEL:          return "Channel 等距通道";
      case OBJ_STDDEVCHANNEL:    return "StdDevChannel 标准差通道";
      case OBJ_TEXT:             return "Text 图表文字";
      case OBJ_BITMAP:           return "Bitmap 位图";
      case OBJ_LABEL:            return "Label 标签";
      case OBJ_BITMAP_LABEL:     return "BitmapLabel 位图标签";
      case OBJ_BUTTON:           return "Button 按钮";
      case OBJ_EDIT:             return "Edit 编辑框";
      case OBJ_RECTANGLE_LABEL:  return "RectLabel 矩形面板";
      case OBJ_EVENT:            return "Event 经济事件";
      case OBJ_ARROW:            return "Arrow 箭头";
     }
   return("OBJ_" + IntegerToString(t));   //未知类型输出编号
  }
//---- 颜色转 R,G,B 文本
string ColorToStr(color c)
  {
   int v = (int)c;
   return(IntegerToString(v % 256) + "," + IntegerToString((v / 256) % 256) + "," + IntegerToString(v / 65536));
  }
//---- 逻辑转 是/否
string BoolStr(long v) { return((v != 0) ? "是" : "否"); }
//---- 主流程
void OnStart()
  {
   long   cid = ChartID();                                   //当前图表ID
   string sym = ChartSymbol(cid);                            //图表品种
   string stamp = TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES);
   StringReplace(stamp, " ", "_");                          //文件名去空格
   StringReplace(stamp, ":", "-");                          //文件名去冒号
   string fname = InpPrefix + "_" + sym + "_" + stamp + ".txt";
   int    h = FileOpen(fname, FILE_WRITE | FILE_TXT | FILE_ANSI);  //写入 MQL4\Files
   if(h == INVALID_HANDLE)
     {
      Alert("打开文件失败:", IntegerToString(GetLastError()));
      return;
     }
   int total = ObjectsTotal(cid, -1, -1);                    //全部对象
   FileWriteString(h, "图表对象列表  品种:" + sym + "  周期:" + IntegerToString(Period())
      + "  时间:" + TimeToString(TimeCurrent()) + "  共" + IntegerToString(total) + "个对象\r\n");
   string head = "序号\t类型\t名称\t说明\t窗口\t提示";
   if(InpDetail)
      head = head + "\t角\tX\tY\t宽\t高\t颜色\t背景色\t边框色\t线型\t线宽\t背景层\t可选\t已选\t列表隐藏\tZ序\t时间1\t价格1\t时间2\t价格2";
   FileWriteString(h, head + "\r\n");
   for(int i = 0; i < total; i++)
     {
      string name = ObjectName(cid, i, -1, -1);              //第i个对象名
      int    tp   = (int)ObjectGetInteger(cid, name, OBJPROP_TYPE);
      string s = IntegerToString(i + 1) + "\t" + ObjTypeName(tp) + "\t" + name
         + "\t" + ObjectGetString(cid, name, OBJPROP_TEXT)   //说明列=对象文本
         + "\t0"                                             //MT4对象全在主图,窗口固定0
         + "\t" + ObjectGetString(cid, name, OBJPROP_TOOLTIP);
      if(InpDetail)
         s = s + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_CORNER))
            + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_XDISTANCE))
            + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_YDISTANCE))
            + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_XSIZE))
            + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_YSIZE))
            + "\t" + ColorToStr((color)ObjectGetInteger(cid, name, OBJPROP_COLOR))
            + "\t" + ColorToStr((color)ObjectGetInteger(cid, name, OBJPROP_BGCOLOR))
            + "\t" + ColorToStr((color)ObjectGetInteger(cid, name, OBJPROP_BORDER_COLOR))
            + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_STYLE))
            + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_WIDTH))
            + "\t" + BoolStr(ObjectGetInteger(cid, name, OBJPROP_BACK))
            + "\t" + BoolStr(ObjectGetInteger(cid, name, OBJPROP_SELECTABLE))
            + "\t" + BoolStr(ObjectGetInteger(cid, name, OBJPROP_SELECTED))
            + "\t" + BoolStr(ObjectGetInteger(cid, name, OBJPROP_HIDDEN))
            + "\t" + IntegerToString((int)ObjectGetInteger(cid, name, OBJPROP_ZORDER))
            + "\t" + TimeToString((datetime)ObjectGetInteger(cid, name, OBJPROP_TIME1), TIME_DATE | TIME_MINUTES)
            + "\t" + DoubleToString(ObjectGetDouble(cid, name, OBJPROP_PRICE1), Digits())
            + "\t" + TimeToString((datetime)ObjectGetInteger(cid, name, OBJPROP_TIME2), TIME_DATE | TIME_MINUTES)
            + "\t" + DoubleToString(ObjectGetDouble(cid, name, OBJPROP_PRICE2), Digits());
      FileWriteString(h, s + "\r\n");
     }
   FileClose(h);
   Alert("已导出 ", IntegerToString(total), " 个对象 → ", TerminalInfoString(TERMINAL_DATA_PATH), "\\MQL4\\Files\\", fname);
  }
//
