#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include <vector>
#include <string>
#include <map>
#include <cmath>
#include <algorithm>
#include <random>
#include <fstream>
using namespace std;
const int W=1920,H=1080;
using byte_t=unsigned char;
byte_t pix[H][W][4];
CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
CGContextRef c;
using uint=unsigned int;
constexpr int white=0xe5e3e3,muted=0xb8b6bf,red=0xff3939,ink=0x100608;
double T;
double sat(double v){return clamp(v,0.,1.);}
double ease(double v){v=sat(v);return 1-pow(1-v,5);}
double sm(double v){v=sat(v);return v*v*(3-2*v);}
double spring(double v){v=max(v,0.);return 1-exp(-8*v)*cos(6.7*v);}
void color(int col,double a=1){CGContextSetRGBFillColor(c,(col>>16)/255.,(col>>8&255)/255.,(col&255)/255.,sat(a));}
void box(double x,double y,double w,double h,int col,double a=1){
    if(w<=0||h<=0||a<=0)return;
    color(col,a);CGContextFillRect(c,CGRectMake(x,H-y-h,w,h));
}
void roundbox(double x,double y,double w,double h,double r,int col,double a=1){
    auto p=CGPathCreateWithRoundedRect(CGRectMake(x,H-y-h,w,h),r,r,nullptr);
    color(col,a);CGContextAddPath(c,p);CGContextFillPath(c);CGPathRelease(p);
}
void cross(int x,int y,int size=12,double a=1,int col=0xff5954){
    box(x-size,y,2*size+1,1,col,a);box(x,y-size,1,2*size+1,col,a);
    box(x-1,y-1,3,3,col,a*.83);
}
struct Label{CGImageRef im;double w,h,ax,ay;};
map<string,Label> cache;
void blur(vector<byte_t>& data,int w,int h,int r){
    vector<byte_t> tmp(w*h);
    for(int p=0;p<3;p++){
        for(int y=0;y<h;y++){
            int val=0;
            for(int x=-r;x<w;x++){
                if(x+r<w)val+=data[y*w+x+r];
                if(x>r)val-=data[y*w+x-r-1];
                if(x>=0)tmp[y*w+x]=val/(2*r+1);
            }
        }
        for(int x=0;x<w;x++){
            int val=0;
            for(int y=-r;y<h;y++){
                if(y+r<h)val+=tmp[(y+r)*w+x];
                if(y>r)val-=tmp[(y-r-1)*w+x];
                if(y>=0)data[y*w+x]=val/(2*r+1);
            }
        }
    }
}
Label makeLabel(string str,string font,double size,double track,int col,int mode){
    double ss=(mode?1.25:2.);
    auto f=CTFontCreateWithName((__bridge CFStringRef)@(font.c_str()),ss*size,nullptr);
    NSDictionary *attrs=@{(__bridge id)kCTFontAttributeName:(__bridge id)f,(__bridge id)kCTKernAttributeName:@(track*ss),(__bridge id)kCTForegroundColorFromContextAttributeName:@YES};
    NSMutableAttributedString *ns=[[NSMutableAttributedString alloc] initWithString:@(str.c_str()) attributes:attrs];
    if(str=="bowie" && mode)[ns addAttribute:(__bridge id)kCTKernAttributeName value:@(size*ss*.016) range:NSMakeRange(2,1)];
    auto l=CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)ns);
    auto b=CTLineGetBoundsWithOptions(l,kCTLineBoundsUseGlyphPathBounds);
    int pad=mode==1?ceil(size*.21*ss):mode==2?ceil(size*.07*ss):4;
    int w=ceil(b.size.width)+pad*2,h=ceil(b.size.height)+pad*2;
    vector<byte_t> m(w*h);
    auto ctx=CGBitmapContextCreate(m.data(),w,h,8,w,nullptr,kCGImageAlphaOnly);
    CGContextSetTextPosition(ctx,pad-b.origin.x,pad-b.origin.y);
    CGContextSetShouldSmoothFonts(ctx,false);
    CGContextSetGrayFillColor(ctx,1,1);
    CTLineDraw(l,ctx);
    CGContextRelease(ctx);CFRelease(l);CFRelease(f);
    auto soft=m,wide=m;
    if(mode==1){blur(soft,w,h,max(2,int(.011*size*ss)));blur(wide,w,h,max(5,int(.061*size*ss)));}
    if(mode==2){blur(m,w,h,max(2,int(.006*size*ss)));blur(wide,w,h,max(4,int(.018*size*ss)));}
    vector<byte_t> out(w*h*4);
    for(int y=0;y<h;y++){
        double v=sat((y-pad)/b.size.height);
        for(int x=0;x<w;x++){
            int i=y*w+x;
            double a=m[i]/255.,r=col>>16,g=(col>>8&255),bl=col&255;
            if(mode==1){
                double bloom=min(.93,soft[i]*.39/255.+wide[i]*.75/255.);
                double alpha=a+bloom*(1-a);
                double shine=pow(1-v,5)*38+pow(v,10)*36+6*sin(x*.005+1.3);
                r=(255-19*sin(M_PI*v))*a+251*(1-a)*bloom;
                g=(31+shine)*a+7*(1-a)*bloom;
                bl=(31+shine*.78)*a+9*(1-a)*bloom;
                a=alpha;
            }else{
                if(mode==2)a=(a*v+wide[i]/255.*(1-v))*.57*pow(sat(1-(1-v)*1.13),2.75);
                r*=a;g*=a;bl*=a;
            }
            out[4*i]=r;out[4*i+1]=g;out[4*i+2]=bl;out[4*i+3]=255*a;
        }
    }
    auto cg=CGBitmapContextCreate(out.data(),w,h,8,w*4,rgb,kCGImageAlphaPremultipliedLast);
    auto img=CGBitmapContextCreateImage(cg);CGContextRelease(cg);
    return {img,w/ss,h/ss,b.size.width/ss,b.size.height/ss};
}
Label label(string s,string font,double fs,double track,int col,int mode=0){
    string key=s+'|'+font+to_string(fs)+'|'+to_string(track)+'|'+to_string(col)+'|'+to_string(mode);
    if(!cache.count(key))cache[key]=makeLabel(s,font,fs,track,col,mode);
    return cache[key];
}
void draw(Label l,double x,double y,double a,double sx=1,double sy=1,int align=0){
    if(a<.002)return;
    x-=align*l.ax*sx/2;
    CGContextSaveGState(c);CGContextSetAlpha(c,sat(a));
    CGContextTranslateCTM(c,x,H-y);CGContextScaleCTM(c,sx,sy);
    CGContextDrawImage(c,CGRectMake(-l.w/2,-l.h/2,l.w,l.h),l.im);
    CGContextRestoreGState(c);
}
void mono(string str,double x,double y,double size,double a=1,int co=white,double kern=.22,int align=0,double maxw=W,string font="Menlo-Regular"){
    if(a<.002)return;
    auto l=label(str,font,size,kern*size,co);
    double k=min(1.,maxw/l.ax);
    draw(l,x,y,a,k,k,align);
}
void big(string str,double x,double bottom,double width,double a=1,double z=1,double reflect=.8,double gap=16,double tracking=-.054,string font="Didot"){
    if(a<.002)return;
    double fs=width>900?450:225;
    auto l=label(str,font,fs,tracking*fs,red,1);
    double k=width/l.ax*z;
    draw(l,x,bottom-l.ay*k*.5,a,k,k);
    if(reflect>0){
        auto ref=label(str,font,fs,tracking*fs,0xff2724,2);
        draw(ref,x,bottom+gap+ref.ay*k*.38,a*reflect,k,-k*.76);
    }
}
float clouds[2][1600][2560];
float grain[H][W];
struct Spark{double x,y,r,v,p;};
vector<Spark> sparks;
void init(){
    for(int i=0;i<2;i++)ifstream("cloud"+to_string(i)+".bin",ios::binary).read((char*)clouds[i],sizeof clouds[i]);
    mt19937 rng(511);
    auto u=[&]{return rng()/4294967296.;};
    for(auto &row:grain)for(auto &v:row)v=(u()+u()+u()-1.5)*2.6;
    for(int i=0;i<390;i++)sparks.push_back({u()*W,u()*H,.55+pow(u(),5)*2.7,4+u()*17,u()*6.28});
    c=CGBitmapContextCreate(pix,W,H,8,W*4,rgb,kCGImageAlphaPremultipliedLast);
    CGContextSetInterpolationQuality(c,kCGInterpolationHigh);
}
float noise(int j,float x,float y){
    int u=x,v=y;
    float a=x-u,b=y-v;
    auto p=&clouds[j][v][u];
    return (1-b)*((1-a)*p[0]+a*p[1])+b*((1-a)*p[2560]+a*p[2561]);
}
float sq(float x){return x*x;}
void bg(double t,bool flash,double beat,double horizon,double strength){
    float lit[H/2+1][W/2+1];
    const float shift=t*9;
    for(int j=0;j<=H/2;j++){
        float y=j*2,Y=(y-540)/540.;
        float w=sin(y*.005+t*.36)*21,dy=cos(y*.006+t*.4)*31;
        float line=expf(-abs(y-horizon)/46)*strength;
        for(int i=0;i<=W/2;i++){
            float x=2*i,X=(x-960)/960.;
            float field=1-.34*X*X-.48*Y*Y;
            if(flash){
                lit[j][i]=193+47*field-9*Y+beat*39+noise(0,x+100+shift,y+120)*6;
                continue;
            }
            float b=noise(1,x+420-shift*.94+w,y+53+shift*.91);
            float a=noise(0,x+64+shift*1.17+b*52,y+228+dy-shift*.64+b*40);
            float dist=Y-(.41+.20*X-.56*X*X+.26*sinf(X*4+t*.27));
            float fog=1/(1+6*dist*dist);
            float side=1/(1+sq(3.15*(X+.76))+sq(2.4*(Y+.23)))+1/(1+sq(3.55*(X-.79))+sq(2.16*(Y-.17)));
            float light=(.04+.72*a+.48*b+1.2*a*b)*(fog*.32+side*.94+.072);
            lit[j][i]=min(184.,(light*(124-60*strength*sm((y-horizon)/90))+line*(41+21*b)+beat*36)*max(0.f,field)+.1f);
        }
    }
    for(int y=0;y<H;y++){
        auto p=lit[y/2],q=lit[(y+1)/2];
        for(int x=0;x<W;x++){
            int i=x/2,k=(x+1)/2;
            float v=(p[i]+p[k]+q[i]+q[k])*.25f;
            float d=grain[y][x]+.37f*grain[(y+int(t*60)*41)%H][x];
            auto dest=pix[y][x];
            dest[0]=min(255.f,(flash?v:5+v)+d);
            dest[1]=flash?36+(v-220)*.2+d:5+v*.049+d;
            dest[2]=flash?34+(v-220)*.21+d:7+v*.069+d;
            dest[3]=255;
        }
    }
    if(!flash)for(auto &p:sparks){
        double x=fmod(p.x+sin(p.p+t*.46)*24+W,W), y=fmod(p.y-t*p.v+H,H);
        double a=(.5+.5*sin(t*1.64+p.p))*sm((y-20)/230)*sm((H-y)/180);
        double d=p.r;box(x-d,y-d,d*3,d*3,red,.074*a);
        box(x,y,d,.92*d,0xff7061,.68*a);
    }
}
void rule(int y,double start,double end,double alpha=1,bool vert=false){
    int x1=round(start),x2=round(end);
    for(int i=-13;i<=13;i++){
        double a=alpha*(i?.145*exp(-abs(i)*.27):.94);
        if(vert)box(y+i,x1,1,x2-x1,i?red:0xff4940,a);
        else box(x1,y+i,x2-x1,1,i?red:0xff4940,a);
    }
}
void horizon(int y,double p,double alpha=1){
    int len=round(960*ease(p));
    rule(y,960-len,960+len,alpha);
    for(int v:{-1,1}){
        double x=960+v*len;
        cross(124+(v>0)*1672,y,15,alpha*sm((p-.24)*4));
        if(p<1)for(int i=0;i<160;i++)box(x-v*i,y-1,1,3,0xffb3a7,(1-i/160.)*alpha*(1-p));
    }
}
void title(double u,int kind){
    bool outro=kind==1,still=kind>=2,social=kind==3;
    double appear=sm((u-.15)/.5),d=ease((u-.15)/1.05);
    double bottom=665+(1-d)*44;
    int h=685;
    if(outro){
        int off=round(145*ease(u/.55));
        rule(960,540+off-540*(1-ease(u/.44)),540+off+540*(1-ease(u/.44)),1-ease(u/.51),true);
        horizon(540+off,1);
        cross(960,540+off,16,1-ease(u/.48));
    }else horizon(h,u/1.1);
    double z=.93+.062*spring((u-.12)/1.15)+.0052*u;
    big("bowie",960,bottom,1100,appear,still?1:z,1,39,-.055);
    auto top=outro?"WRITTEN IN BLOOD":"DAILY DIAGNOSTICS · PRECISION CLEANUP";
    double fade=sm((u-.45)/.45);
    mono(top,960,151+(1-ease((u-.45)/.6))*14,social?29:25,fade,white,.26);
    if(still){
        if(social){
            mono("1.69 ms STARTUP  ·  1.71 MB BINARY  ·  ZERO TELEMETRY",960,881,29,1,white,.16);
            mono("1 DYLIB  ·  WRITTEN IN BLOOD",960,955,23,1,muted,.24);
        }else mono("1.69 ms STARTUP   ·   1.71 MB BINARY   ·   1 DYLIB   ·   ZERO TELEMETRY   ·   WRITTEN IN BLOOD",960,911,22,1,white,.17,0,1710);
    }else if(outro)mono("github.com/onlydole/bowie",960,896,36,sm((u-.66)/.39),white,.095);
    else mono("WRITTEN IN BLOOD · 1.71 MB SINGLE BINARY",960,904,24,sm((u-.63)/.42),white,.23);
}
void output(){CGContextFlush(c);fwrite(pix,1,sizeof pix,stdout);}
void compare(double u){
    double a=sm(u/.28),z=1+.087*(1-spring(u/.88))+.009*u/4.6;
    double reveal=ease(u/.86);
    rule(960,540-394*reveal,540+394*reveal,a,true);
    cross(960,146,14,a);cross(960,934,14,a);
    big("42×",474,610,698,a,z,.78,32,-.011);
    mono("FASTER THAN MOLE",474,773,27,sm((u-.31)/.4),white,.26);
    mono("STARTUP  /  --version",1080,218,27,a,white,.21,-1);
    string apps[]={"bowie","cleanmymac","mole"};
    string times[]={"1.69 ms","21.42 ms","71.32 ms"};
    double vals[]={1.69,21.42,71.32};
    for(int i=0;i<3;i++){
        double v=u-.36-i*.25,al=sm(v/.23),p=ease(v/1.12);
        int y=354+i*158;
        mono(apps[i],1080,y,36,al,i?white:0xff5a51,.022,-1);
        mono(times[i],1780,y,36,al,i?white:0xff5a51,.022,1);
        box(1080,y+47,700,13,0x665b64,.37*al);
        box(1080,y+47,700*p*vals[i]/vals[2],13,i?0xa5a5b2:red,al);
        if(!i)for(int j=1;j<=9;j++)box(1080-j,y+47-j,700*p*vals[i]/vals[2]+2*j,13+2*j,red,.055*al);
    }
    mono("APPLE SILICON · MEDIAN OF 5 RUNS",1430,856,23,sm((u-.91)/.32),muted,.22);
}
void terminal(double u){
    double a=sm(u/.23),z=.954+.046*spring(u/.88);
    rule(545,0,1920,.63);cross(82,545);cross(1838,545);
    CGContextSaveGState(c);
    CGContextTranslateCTM(c,960,540-(1-ease(u/.69))*43);
    CGContextScaleCTM(c,z,z);
    CGContextTranslateCTM(c,-960,-540);
    int x=180,y=134,w=1114,h=812;
    for(int j=1;j<55;j+=3)roundbox(x-j,y-j,w+2*j,h+2*j,24+j,0xd91922,.019*(1.-j/56.)*a);
    roundbox(x,y,w,h,24,0xff423d,a);
    roundbox(x+2,y+2,w-4,h-4,22,0x0c090e,a);
    box(x+39,y-4,232,10,0x0c090e,a);
    mono("bowie status",x+154,y,27,a,0xff544b,.019,0,222,"Menlo-Bold");
    int left=x+40;
    auto row=[&](string s,int xx,int yy,int co=white,double opacity=1,double size=25){
        mono(s,xx,yy,size,a*opacity,co,0,-1);
    };
    int mint=0x52dbab,amber=0xffb853;
    row("Health",left,196);row("● 100 Excellent",left+118,196,mint);
    row("macbook-air · macOS · up 3d 14h",left+438,196,muted);
    box(x,252,w,1,red,.79*a);
    string keys[]={"CPU","MEM","DISK","POWER"},pct[]={"24.8%","54.1%","48.2%","86%"};
    string details[]={"load 1.84 / 1.62 (10c)","17.3 GB / 32.0 GB (normal)","482 GB used · 518 GB free","on battery · 42 cycles · Normal"};
    int filled[]={5,11,10,17};
    for(int i=0;i<4;i++){
        int yy=309+60*i;
        double v=u-.29-i*.23,al=sm(v/.18);
        row(keys[i],left,yy,white,al);
        if(i!=3)for(int k=0;k<20;k++){
            int xx=left+115+k*14;
            box(xx,yy-12,11,25,0x39333f,a*al);
            box(xx,yy-12,11,25,i==1?amber:mint,a*al*sat(ease(v/.69)*filled[i]-k));
        }
        row(pct[i],left+(i==3?115:431),yy,i==1?amber:mint,al);
        row(details[i],left+(i==3?219:556),yy,muted,al,24);
    }
    box(x,545,w,1,red,.79*a);
    double b=sm((u-1.02)/.36);
    row("TOP PROCESSES",left,593,0xff5950,b);
    row("SAMPLE DATA",left+865,593,muted,b,20);
    string names[]={"WindowServer","bowie","mdworker_shared","clang","Spotlight"};
    string cpu[]={"18.4%","12.1%","6.3%","4.2%","2.1%"};
    string pid[]={"142","4821","908","5104","612"};
    for(int i=0;i<5;i++){
        int yy=659+56*i;
        double al=sm((u-1.05-i*.055)/.25);
        row(names[i],left,yy,white,al);
        mono(cpu[i],left+637,yy,25,al*a,white,0,1);
        row("pid "+pid[i],left+790,yy,muted,al);
    }
    CGContextRestoreGState(c);
    box(1324,496,484,89,0x070609,0);
    string nums[]={"1.71 MB","1","35.3 ms"},caps[]={"ARM64","DYLIB","10K FILES"};
    int widths[]={334,59,345};
    for(int i=0;i<3;i++){
        double v=u-.29-i*.46,al=sm(v/.32);
        double yy=288+i*240;
        if(i==1)yy-=28;
        big(nums[i],1568,yy,widths[i],al,.92+.08*spring(v/.82),0,0,-.03);
        mono(caps[i],1568,yy+(i==1?103:54),24,al,white,.23);
    }
}
void punch(double u,bool seeds){
    string title=seeds?"200 / 200":"ZERO TELEMETRY";
    auto l=label(title,"Didot",210,-1,ink);
    double k=(seeds?1170:1640)/l.ax*(1+.061*exp(-u*11)+.014*u);
    draw(l,960,488,1,k,k);
    double a=ease(u/.32);
    mono(seeds?"FUZZ SEEDS PASSED · 0 LINT FINDINGS · PURE BLOOD":"NO NET · NO DNS · 6-LAYER SEALED SAFETY · 0 UNSAFE",960,718+(1-a)*13,27,.64+a*.36,ink,.22,0,1660,"Menlo-Bold");
    for(int x:{124,1796})for(int y:{134,946})cross(x,y,16,.94,ink);
}
void grid(double u){
    double v=ease(u/.52);
    rule(540,960-960*v,960+960*v,1);
    rule(960,540-540*v,540+540*v,1,true);
    box(958,516,5,49,0xff413d,.62);box(936,538,49,5,0xff413d,.62);cross(960,540,24,1,0xffe4dc);
    cross(124,540,13,v);cross(1796,540,13,v);cross(960,90,13,v);cross(960,990,13,v);
    string metrics[]={"1.69 ms","1.71 MB","35.3 ms","6 LAYERS"};
    string sub[]={"STARTUP · 42× FASTER THAN MOLE","SINGLE BINARY · 1 DYLIB · 0 GC","10,000-FILE ANALYZE · 3.52 MB RSS","SEALED SAFETY · TRASH FIRST"};
    int widths[]={550,578,569,652};
    for(int j=0;j<4;j++){
        double x=j%2?1440:480,y=j<2?290:803;
        double t=u-.17*j,a=sm(t/.27);
        big(metrics[j],x,y+24*(1-ease(t/.52)),widths[j],a,.93+.07*spring(t/.75),.52,14,j==3?-.008:-.022);
        mono(sub[j],x,y+110,22,sm((t-.15)/.36),white,.195,0,785);
    }
}
void scene(int frame){
    T=frame/60.;
    int act=T<3.2?0:T<7.8?1:T<12.2?2:T<14.1?3:T<15.6?4:T<20.4?5:6;
    double cut[]={0,3.2,7.8,12.2,14.1,15.6,20.4,24};
    double u=T-cut[act],left=cut[act+1]-T;
    bool flash=act==3||act==4;
    double r=act==0?sm(u/.53):act==6?ease(u/.6):0;
    bg(T,flash,exp(-u*10)*(act==0?0.:1.),685,r);
    if(act==0||act==6)title(u,act==0?0:1);
    if(act==1)compare(u);
    if(act==2)terminal(u);
    if(flash)punch(u,act==4);
    if(act==5)grid(u);
    if(act==0)box(0,0,W,H,0x050507,1-sm(u/.41));
    if(act==6)box(0,0,W,H,0x050507,sm((u-2.58)/.88));
    if(act==0||act==1)box(0,0,W,H,0x050507,.76*sm(1-left/.19));
    output();
}
int main(int argc,char**argv){
    init();
    string job=argv[1];
    if(job=="still"){
        for(int n=0;n<2;n++)@autoreleasepool{
            T=2;bg(T,false,0,685,1);title(T,2+n);output();
        }
    }else if(job=="test"){
        for(int k:{120,360,600,792,888,1080,1332})@autoreleasepool{scene(k);}
    }else for(int k=0;k<1440;k++)@autoreleasepool{scene(k);}
}
