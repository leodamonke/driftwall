// Original scenes, drawn from scratch. Every one loops perfectly over uniform `ph` (0..1):
// motion is either sines at whole multiples of the loop, or periodic noise scrolled by its period.
#include <metal_stdlib>
using namespace metal;
constant float TAU = 6.28318530718;

struct U { float2 res; float ph; int scene; int mood; int pass; }; // mood: 0 dawn, 1 day, 2 dusk, 3 night

float h1(float2 p){ float3 q=fract(float3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float h3(float3 p){ p=fract(p*.1031); p+=dot(p,p.zyx+31.32); return fract((p.x+p.y)*p.z); }
float2 h2(float2 p){ return float2(h1(p),h1(p+71.7)); }
float2 md(float2 a, float2 b){ return a-b*floor(a/b); }
float3 md(float3 a, float3 b){ return a-b*floor(a/b); }

float vn(float2 p, float2 per){
  float2 i=floor(p), f=fract(p); f=f*f*f*(f*(f*6-15)+10);
  float a=h1(md(i,per)), b=h1(md(i+float2(1,0),per)), c=h1(md(i+float2(0,1),per)), d=h1(md(i+1,per));
  return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}
float vn3(float3 p, float3 per){
  float3 i=floor(p), f=fract(p); f=f*f*(3-2*f);
  float r[2];
  for(int z=0;z<2;z++){
    float a=h3(md(i+float3(0,0,z),per)), b=h3(md(i+float3(1,0,z),per)), c=h3(md(i+float3(0,1,z),per)), d=h3(md(i+float3(1,1,z),per));
    r[z]=mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
  }
  return mix(r[0],r[1],f.z);
}
float fbm(float2 p, float2 per, int oct){ float s=0,a=.5; for(int i=0;i<oct;i++){ s+=a*vn(p,per); p=p*2+float2(0); per*=2; a*=.5; } return s; }
float fbm3(float3 p, float3 per, int oct){ float s=0,a=.5; for(int i=0;i<oct;i++){ s+=a*vn3(p,per); p*=2; per*=2; a*=.5; } return s; }
constant float2 BIG = float2(4096);

float3 stars(float2 p, float ph, float dens){
  float3 c=0;
  for(int l=0;l<3;l++){
    float s=26.*(l+1); float2 g=p*s, i=floor(g), f=fract(g)-.5; float2 r=h2(i+l*37.);
    if(r.x<dens){ float2 o=(h2(i+9.+l*11.)-.5)*.7; float d=length(f-o);
      float tw=.72+.28*sin(TAU*(ph*floor(1+r.y*5)+r.x*50.));
      float m=pow(r.y,5.)*1.6+.22; float w=.028*(l+1);
      c+=m*tw*exp(-d*d/(w*w))*mix(float3(1,.86,.72),float3(.72,.85,1),h1(i+3.)); }
  }
  return c;
}

// 0 Aurora over a lake
float3 auroraSky(float2 p, float ph){
  float3 c=mix(float3(.012,.05,.085),float3(.004,.008,.03),smoothstep(0.,.9,p.y));
  c+=stars(p,ph,.10);
  float a=TAU*ph;
  for(int k=0;k<3;k++){
    float fk=k;
    float x=p.x*(1.1+.25*fk)+fk*3.1;
    float warp=.16*sin(x*1.7+a+fk)+.09*sin(x*3.9-a+fk*2.)+.05*sin(x*7.1+2*a);
    float base=.20+.13*fk+warp;
    float h=p.y-base;
    // fine vertical rays, sliding sideways
    float ry=x*9.+warp*22.;
    float rays=.45*vn(float2(ry+8.*ph*(k%2?1.:-1.),fk*7.),float2(8,BIG.y))+.55*vn(float2(ry*2.7+16.*ph*(k%2?-1.:1.),fk*5.+2.),float2(16,BIG.y));
    rays=smoothstep(.15,.95,rays);
    float tall=.22+.36*rays;
    float body=smoothstep(-.035,.02,h)*exp(-max(h,0.)/tall*2.1);
    float pulse=.65+.35*sin(x*1.3+a*(k==1?-1.:1.)+fk*2.);
    float3 col=mix(float3(.10,1.,.52),float3(.16,.45,1.),smoothstep(.0,.35,h));
    col=mix(col,float3(.72,.20,.95),smoothstep(.22,.62,h));
    c+=col*body*(.25+.95*rays)*pulse*(.62-.13*fk);
  }
  return c;
}
float ridge(float x, float s, float seed, int o){ return fbm(float2(x*s+seed,seed),BIG,o); }
float3 aurora(float2 p, float ph){
  float hz=-.20; float3 c;
  bool w=p.y<hz; float2 q=p; float dep=0;
  if(w){ dep=(hz-p.y); float per=1./(dep+.035);
    q.y=2*hz-p.y; 
    float r=sin(per*2.6+TAU*ph*3.+p.x*5.)+.6*sin(per*5.3-TAU*ph*4.+p.x*13.)+.5*sin(per*9.1+TAU*ph*6.-p.x*21.);
    q.x+=r*.0035*(1+dep*5.); q.y+=r*.012*(.4+dep*3.); }
  c=auroraSky(q+float2(0,.12),ph);
  float m1=hz+.02+.30*pow(ridge(q.x,1.5,11.,7),1.5);
  float m2=hz+.005+.17*pow(ridge(q.x,2.6,31.,7),1.4);
  float e=.0012;
  c=mix(c,float3(.012,.035,.055)+float3(.0,.03,.022)*smoothstep(hz,m1,q.y),smoothstep(e,-e,q.y-m1));
  // pine trees on the near shore
  float tx=q.x*46.; float ti=floor(tx); float tr=h1(float2(ti,5.)); float tf=abs(fract(tx)-.5);
  float th=(.018+.036*tr)*(.6+.8*ridge(q.x,3.,77.,3)); float yy=(q.y-(m2-.006))/th;
  float tree=step(0.,yy)*step(yy,1.)*smoothstep(.02,-.02,tf-(1-yy)*.42*(.72+.28*fract(-yy*6.)));
  float near=max(smoothstep(e,-e,q.y-m2),tree);
  c=mix(c,float3(.003,.010,.016),near);
  if(w){ c*=mix(.80,.42,smoothstep(0.,.35,dep)); c+=float3(.002,.012,.018); }
  c+=float3(.03,.10,.09)*exp(-abs(p.y-hz)*42.)*(.5+.5*fbm(float2(p.x*2.+4.*ph,3.),float2(4,BIG.y),4));
  return c;
}

// 1 Tide: moonlit open sea
constant float2 WD[14]={float2(.8,.6),float2(-.35,.94),float2(.96,-.28),float2(.2,.98),float2(-.75,.66),float2(.55,.835),float2(-.1,.995),float2(.9,.44),float2(-.55,.835),float2(.33,.944),float2(.7,-.71),float2(-.9,.436),float2(.05,.999),float2(.62,.785)};
float seaH(float2 x, float ph, int n){
  float h=0, k=.55, a=.50;
  for(int i=0;i<n;i++){
    float w=max(1.,round(sqrt(9.8*k)*20./TAU*.42)); // whole cycles per loop
    float s=dot(WD[i%14],x)*k+TAU*ph*w+i*2.4; float v=exp(sin(s)-1.);
    h+=a*v; x-=WD[i%14]*a*v*cos(s)*.35; k*=1.32; a*=.755;
  }
  return h;
}
struct Sea { float3 low, mid, top, glow, sun, cloudA, cloudB, deep, lit, dir; };
constant Sea SEA[4]={
 {float3(.95,.62,.50),float3(.45,.48,.66),float3(.16,.26,.50),float3(.8,.40,.20),float3(1,.72,.45),float3(.55,.42,.50),float3(1.1,.72,.55),float3(.03,.09,.14),float3(.05,.20,.20),float3(-.22,.105,1)},
 {float3(.62,.78,.90),float3(.28,.52,.82),float3(.10,.28,.62),float3(.10,.09,.07),float3(1,.96,.86),float3(.80,.86,.92),float3(1.1,1.08,1.02),float3(.01,.11,.20),float3(.05,.32,.34),float3(.28,.50,1)},
 {float3(.95,.34,.20),float3(.38,.14,.32),float3(.08,.06,.22),float3(1.0,.32,.11),float3(1,.50,.25),float3(.26,.11,.22),float3(1.1,.38,.25),float3(.02,.03,.07),float3(.10,.10,.14),float3(.16,.085,1)},
 {float3(.30,.22,.30),float3(.035,.07,.17),float3(.012,.022,.07),float3(.55,.26,.16),float3(1,.86,.68),float3(.16,.13,.22),float3(.75,.52,.42),float3(.010,.045,.075),float3(.03,.16,.17),float3(.20,.235,1)}};
float3 seaSky(float3 d, float3 m, float ph, int o){ constant Sea& P=SEA[o];
  float y=max(d.y,0.);
  float3 c=mix(P.low,P.mid,smoothstep(0.,.30,y));
  c=mix(c,P.top,smoothstep(.2,.8,y));
  c+=P.glow*exp(-y*17.)*exp(-2.5*d.x*d.x);
  float mu=dot(d,m); 
  c+=P.sun*(.30*pow(max(mu,0.),180.)+.11*pow(max(mu,0.),12.));
  c+=smoothstep(.99935,.99950,mu)*P.sun*1.7;
  float2 q=d.xz/(d.y+.12); float cl=fbm(float2(q.x*1.1,q.y*.55-4.*ph)+20.,float2(BIG.x,4),6);
  c=mix(c,mix(P.cloudA,P.cloudB,pow(max(mu,0.),9.)),smoothstep(.50,.80,cl)*.62*smoothstep(.01,.12,y));
  return c;
}
float3 tide(float2 p, float ph, int o){ constant Sea& P=SEA[o];
  float bob=.10*sin(TAU*ph)+.05*sin(TAU*ph*2.+1.);
  float3 ro=float3(0,2.55+bob,0), d=normalize(float3(p.x+.0,p.y-.02+.006*sin(TAU*ph+1.),1.35));
  float3 m=normalize(P.dir);
  if(d.y>-.0015) return seaSky(d,m,ph,o);
  float t=(ro.y-1.75)/-d.y, t1=ro.y/-d.y; float pt=t;
  for(int i=0;i<90;i++){ float3 x=ro+d*t; float dh=x.y-seaH(x.xz,ph,12); if(dh<.0008*t) break; pt=t; t+=dh*.62; if(t>t1){t=t1;break;} }
  t=min(t,900.);
  float2 x=(ro+d*t).xz; float e=max(.004,t*.0011); int n=t<25.?26:(t<90.?20:14);
  float h=seaH(x,ph,n), hx=seaH(x+float2(e,0),ph,n), hz=seaH(x+float2(0,e),ph,n);
  float3 nn=normalize(float3(h-hx,e,h-hz)); nn=normalize(mix(nn,float3(0,1,0),.80*min(1.,sqrt(t*.009))));
  float f=.03+.97*pow(1-max(dot(nn,-d),0.),5.);
  float3 r=reflect(d,nn); r.y=abs(r.y);
  float3 c=seaSky(r,m,ph,o)*f;
  float3 deep=P.deep;
  c+=deep*(.45+.5*h)+P.lit*pow(max(h-.72,0.),1.6)*exp(-t*.02);
  float sp=pow(max(dot(r,m),0.),420.); c+=P.sun*sp*2.2;
  float3 hzc=seaSky(normalize(float3(d.x,.004,d.z)),m,ph,o);
  return mix(c,hzc,1-exp(-t*.0065));
}

// 2 Cloudline: flying above clouds at sunrise
float cd(float3 x, float ph, int o){
  float3 q=x*.42; q.z+=8.*ph; // period 8 in z => flies one full period per loop
  float n=fbm3(q,float3(4096,4096,8),o);
  float top=smoothstep(1.05,-.9,x.y);
  return clamp((n*1.62+top*.62-1.18)*1.9,0.,1.);
}
struct Air { float3 low, mid, top, glow, lit, ambA, ambB; };
constant Air AIR[4]={
 {float3(1.,.62,.40),float3(.30,.42,.72),float3(.09,.17,.42),float3(1.,.55,.25),float3(1.25,.78,.50),float3(.17,.17,.34),float3(.40,.46,.70)},
 {float3(.72,.85,.96),float3(.26,.50,.86),float3(.06,.22,.58),float3(.40,.36,.28),float3(1.10,1.05,.96),float3(.36,.46,.62),float3(.60,.70,.86)},
 {float3(1.,.36,.22),float3(.42,.18,.42),float3(.09,.07,.26),float3(1.,.30,.12),float3(1.25,.46,.28),float3(.16,.09,.24),float3(.42,.24,.46)},
 {float3(.13,.20,.34),float3(.05,.09,.21),float3(.015,.03,.09),float3(.18,.24,.36),float3(.55,.66,.90),float3(.04,.06,.12),float3(.11,.15,.27)}};
float3 cloudSky(float3 d, float3 s, int o){ constant Air& P=AIR[o];
  float mu=max(dot(d,s),0.); float y=d.y;
  float3 c=mix(P.low,P.mid,smoothstep(-.05,.30,y)); c=mix(c,P.top,smoothstep(.2,.75,y));
  c+=P.glow*(.35*pow(mu,8.)+.6*pow(mu,90.)); c+=P.lit*1.3*smoothstep(.9993,.9997,mu);
  return c;
}
float3 cloudline(float2 p, float ph, float2 px, int w){ constant Air& P=AIR[w];
  float3 ro=float3(0,1.75+.05*sin(TAU*ph),0), d=normalize(float3(p.x+.03*sin(TAU*ph),p.y-.14,1.25)), s=normalize(float3(-.38,.17,1.));
  float3 sky=cloudSky(d,s,w); if(w==3) sky+=stars(p,ph,.12)*smoothstep(.05,.3,d.y); float3 acc=0; float T=1;
  if(d.y<.02||true){
    float t0=d.y<0?max((1.1-ro.y)/d.y,0.):1e5; if(t0>60.) return sky;
    float t=t0+.10*h1(px); // stable dither so the grain does not crawl
    for(int i=0;i<150&&T>.01;i++){
      float3 x=ro+d*t; if(x.y<-2.2||t>60.) break;
      int o=t<14.?6:(t<28.?5:4);
      float den=cd(x,ph,o);
      if(den>.004){
        float l=0; float st=.16; float3 y=x; for(int j=0;j<5;j++){ y+=s*st; l+=cd(y,ph,4)*st; st*=1.55; }
        float beer=exp(-l*2.7); float mu=dot(d,s);
        float phs=.55+1.25*pow(max(mu,0.),6.);
        float3 lit=P.lit*beer*phs*1.35+mix(P.ambA,P.ambB,smoothstep(-1.4,1.,x.y))*.80;
        float dt=.055+t*.016; float a=1-exp(-den*dt*6.5);
        float fog=1-exp(-t*t*.00095); lit=mix(lit,cloudSky(normalize(float3(d.x,.02,d.z)),s,w)*.93,fog);
        acc+=T*a*lit; T*=1-a;
      }
      t+=.055+t*.016;
    }
  }
  float3 far=cloudSky(normalize(float3(d.x,max(d.y,.02),d.z)),s,w);
  return acc+T*(d.y<0?far*.93:sky);
}

// 3 Silk: slow folds of light
float silkH(float2 p, float a){
  float2 q=p; 
  q+=.42*float2(sin(q.y*1.7+a),cos(q.x*1.5-a+1.)); q+=.25*float2(sin(q.y*2.9-a+2.),cos(q.x*2.6+a)); q+=.13*float2(sin(q.y*5.1+a*2.),cos(q.x*4.4-a));
  return .5*sin(q.x*2.4+q.y*1.9+a)+.32*sin(q.x*4.1-q.y*3.1-a+1.7)+.13*sin(q.y*9.+q.x*5.+a);
}
float3 silk(float2 p, float ph){
  float a=TAU*ph; float2 q=p*1.05+float2(.3,.1); float e=.002;
  float h=silkH(q,a), hx=silkH(q+float2(e,0),a), hy=silkH(q+float2(0,e),a);
  float3 n=normalize(float3((h-hx)/e,(h-hy)/e,2.6));
  float3 l=normalize(float3(-.5,.65,.55)), l2=normalize(float3(.8,-.3,.4)), v=float3(0,0,1);
  float df=max(dot(n,l),0.), d2=max(dot(n,l2),0.);
  float g=clamp(.5+.42*h+.20*p.x-.12*p.y,0.,1.);
  float3 base=mix(float3(.05,.03,.22),float3(.42,.05,.42),smoothstep(.1,.5,g)); base=mix(base,float3(.98,.30,.24),smoothstep(.45,.78,g)); base=mix(base,float3(1.,.70,.38),smoothstep(.78,1.,g));
  float sp=pow(max(dot(n,normalize(l+v)),0.),46.), s2=pow(max(dot(n,normalize(l2+v)),0.),22.);
  float3 c=base*(.13+1.05*df*df+.28*d2)+float3(1.,.82,.72)*sp*.38+float3(.35,.35,1.)*s2*.16;
  float fr=pow(1-n.z,2.2); c+=float3(.50,.22,.75)*fr*.45;
  return c*1.05;
}

// 4 Abyss: light shafts and drifting plankton
float3 abyss(float2 p, float ph){
  float a=TAU*ph; float2 s=float2(-.25,1.15); float2 v=p-s; float r=length(v), an=atan2(v.x,-v.y);
  float dep=smoothstep(.75,-.65,p.y);
  float3 c=mix(float3(.05,.50,.62),float3(.004,.050,.13),pow(dep,.72));
  c+=float3(.25,.65,.62)*exp(-r*r*2.6);
  float ray=0; 
  ray+=vn(float2(an*9.+.9*sin(a+an*3.),4.*ph),float2(BIG.x,4)); ray+=.6*vn(float2(an*21.-.9*sin(a),4.*ph+2.),float2(BIG.x,4)); ray+=.3*vn(float2(an*47.+sin(a+2.),8.*ph),float2(BIG.x,8));
  ray=smoothstep(.62,1.62,ray); c+=float3(.30,.85,.82)*ray*.62*exp(-r*1.05)*smoothstep(0.,.5,r+.2);
  // seen-from-below surface shimmer
  float su=smoothstep(.22,.62,p.y); if(su>0){ float2 q=float2(p.x/(1.05-p.y),1./(1.05-p.y))*2.; float k=0; 
    for(int i=0;i<3;i++){ q+=.35*float2(sin(q.y*1.6+a+i),cos(q.x*1.8-a+i*2.)); k+=1./(1.+22.*abs(sin(q.x*1.1+i)*cos(q.y*.9-i))); }
    c+=float3(.45,.95,.90)*pow(k/3.,1.5)*su*.95; }
  for(int l=0;l<5;l++){ float sc=3.+l*2.6; float2 g=p*sc; g.y-=(l%2?2.:1.)*ph*4.; g.x+=.3*sin(a+l+p.y*2.);
    float2 i=floor(g), f=fract(g)-.5; float2 id=float2(i.x,md(i,float2(4)).y); float2 rr=h2(id+l*19.);
    float2 o=(rr-.5)*.6+.12*float2(sin(a+rr.x*TAU),cos(a+rr.y*TAU)); float sz=.02+.05*rr.x*rr.x; if(l==0) sz=.10+.06*rr.y;
    float dd=length(f-o); float b=(l==0?.055*smoothstep(sz,sz*.55,dd):exp(-dd*dd/(sz*sz))*.42)*(.6+.4*sin(a*2.+rr.y*20.))*step(.35,h1(id+l*7.));
    c+=float3(.5,.95,.9)*b*mix(1.,.45,dep); }
  // sandy ridge at the bottom
  float gy=-.47+.10*fbm(float2(p.x*1.3+5.,1.),BIG,5)+.03*sin(p.x*2.); float gm=smoothstep(.012,-.02,p.y-gy);
  float2 q=float2(p.x/(.30-p.y-.05),1./(.30-p.y))*3.; float k=0; for(int i=0;i<3;i++){ q+=.4*float2(sin(q.y*1.5+a+i),cos(q.x*1.6-a+i*2.)); k+=1./(1.+16.*abs(sin(q.x+i)*cos(q.y-i))); }
  c=mix(c,float3(.006,.07,.13)+float3(.05,.30,.33)*pow(k/3.,1.8),gm*.94);
  return c;
}

// 5 Ridgeline: layered mountains in drifting mist
struct Hill { float3 low, mid, top, glow, disc, far, near, mistA, mistB; float2 pos; float size; };
constant Hill HILL[4]={
 {float3(.98,.66,.48),float3(.40,.44,.66),float3(.17,.22,.44),float3(1.,.55,.30),float3(1.35,1.12,.86),float3(.72,.53,.55),float3(.030,.050,.105),float3(1.,.70,.56),float3(.36,.36,.52),float2(.36,.17),.0615},
 {float3(.80,.89,.94),float3(.44,.65,.87),float3(.20,.42,.74),float3(.34,.30,.20),float3(1.5,1.45,1.3),float3(.55,.67,.78),float3(.06,.15,.14),float3(.88,.94,.98),float3(.52,.66,.72),float2(.44,.35),.045},
 {float3(1.,.46,.28),float3(.62,.27,.46),float3(.20,.14,.38),float3(1.,.34,.16),float3(1.5,.80,.42),float3(.66,.33,.42),float3(.045,.03,.09),float3(1.,.48,.42),float3(.34,.22,.44),float2(-.30,.115),.075},
 {float3(.14,.23,.38),float3(.06,.11,.24),float3(.02,.04,.11),float3(.22,.32,.50),float3(1.1,1.12,1.1),float3(.13,.20,.33),float3(.010,.018,.040),float3(.24,.33,.48),float3(.09,.13,.22),float2(.36,.29),.034}};
float3 ridgeline(float2 p, float ph, int o){ constant Hill& P=HILL[o];
  float2 sp=P.pos; float r=length(p-sp);
  float3 c=mix(P.low,P.mid,smoothstep(-.05,.42,p.y)); c=mix(c,P.top,smoothstep(.28,.62,p.y)); if(o==3) c+=stars(p,ph,.10)*smoothstep(.0,.3,p.y);
  c+=P.glow*(.42*exp(-r*4.)+.25*exp(-r*r*70.)); c=mix(c,P.disc,smoothstep(P.size+.001,P.size-.001,r));
  float cl=fbm(float2(p.x*1.4+4.*ph,p.y*6.),float2(4,BIG.y),6); c=mix(c,c*1.02+P.low*.2,smoothstep(.45,.75,cl)*.55*smoothstep(.02,.25,p.y));
  for(int i=0;i<7;i++){ float z=i/6.;
    float per=4.; float sc=mix(2.2,1.1,z); // each layer scrolls one whole noise period or a fraction via sway
    float x=p.x*sc+i*13.7+.05*(1.+z*2.4)*sin(TAU*ph)*sc;
    float base=mix(.115,-.46,pow(z,.92)); float amp=mix(.12,.30,z);
    float n=fbm(float2(x,i*5.),BIG,8); float rg=1-abs(2*fbm(float2(x*.8+40.,i*3.+9.),BIG,7)-1.); 
    float y=base+amp*(n*.55+rg*.55-.42);
    float3 near=P.near, farc=P.far;
    float3 lc=mix(farc,near,pow(z,.62));
    float dy=y-p.y; 
    float mist=fbm(float2(p.x*(1.3+z)+per*ph*(i%2?1.:-1.)+0.,p.y*3.+i*4.),float2(per,BIG.y),5);
    float mm=smoothstep(.0,.30,dy)*(.35+1.05*mist);
    float3 mc=mix(P.mistA,P.mistB,z);
    lc=mix(lc,mc,clamp(mm*(1.-.45*z),0.,.93)); lc+=P.glow*.33*exp(-dy*70.)*exp(-abs(p.x-sp.x)*2.2)*(1-z);
    c=mix(c,lc,smoothstep(-.0009,.0009,dy));
  }
  return c;
}


// 6 Snowfall: quiet pines
struct Snow { float3 low, top, glow, tree, ground; float2 pos; };
constant Snow SNOW[4]={
 {float3(1.,.74,.62),float3(.42,.50,.74),float3(1.,.55,.32),float3(.10,.13,.24),float3(.86,.76,.82),float2(-.42,.06)},
 {float3(.82,.89,.95),float3(.42,.60,.80),float3(.30,.28,.22),float3(.08,.17,.22),float3(.93,.96,1.),float2(.35,.38)},
 {float3(.98,.50,.40),float3(.30,.20,.46),float3(1.,.36,.18),float3(.08,.06,.17),float3(.66,.50,.70),float2(.38,.05)},
 {float3(.17,.25,.40),float3(.025,.05,.13),float3(.16,.24,.40),float3(.012,.03,.06),float3(.34,.44,.62),float2(-.40,.30)}};
float3 snowfall(float2 p, float ph, int o){ constant Snow& P=SNOW[o]; float a=TAU*ph;
  float3 c=mix(P.low,P.top,smoothstep(-.10,.52,p.y)); float r=length(p-P.pos);
  if(o==3){ c+=stars(p,ph,.10)*smoothstep(.05,.3,p.y); c=mix(c,float3(1.05,1.08,1.05),smoothstep(.036,.034,r)); }
  c+=P.glow*(.45*exp(-r*3.2)+.5*exp(-r*r*(o==3?160.:60.)));
  for(int i=0;i<5;i++){ float z=i/4.; float x=p.x+.006*z*sin(a);
    float hill=mix(.03,-.36,pow(z,.85))+.17*(fbm(float2(x*mix(1.6,.8,z)+i*7.3,i*3.),BIG,5)-.5);
    float3 fog=mix(P.low,P.top,.25); float3 tc=mix(fog,P.tree,.22+.78*z), gc=mix(fog,P.ground,.35+.65*z);
    float n=mix(34.,6.5,z);
    for(int k=0;k<2;k++){ float tx=x*n+k*.5+i*5.; float id=floor(tx), rr=h1(float2(id,i*9.+k)); if(rr<.28) continue;
      float th=mix(.075,.40,z)*(.55+.6*h1(float2(id,i+20.))); float sway=.03*z*sin(a*(1+k)+id)*0.4;
      float gy=hill-.02*z-.004; float yy=(p.y-gy)/th; if(yy<0||yy>1) continue;
      float tf=abs(fract(tx)-.5+sway*yy*yy); float tier=fract(-yy*mix(7.,10.,h1(float2(id,3.)))); 
      float wd=(1-yy)*.44*(.62+.38*tier)+.006; float m=smoothstep(.012,-.012,tf-wd);
      float cap=smoothstep(.30,.0,tier)*smoothstep(.1,.5,tf/max(wd,.01)+.45); 
      c=mix(c,mix(tc,gc*1.02,cap*.75),m); }
    float g=smoothstep(.0012,-.0012,p.y-hill); float shade=fbm(float2(x*5.+i*3.,p.y*16.),BIG,4);
    c=mix(c,gc*(.80+.30*shade)*mix(1.,.86,smoothstep(0.,.3,hill-p.y)),g); }
  for(int l=0;l<8;l++){ float z=l/7.; float sc=mix(30.,3.6,pow(z,.8)); int K=int(round(mix(.045,.15,z)*sc*20.));
    float2 g=p*sc; g.x+=.35*sin(a*(1+l%2)+l*1.7+p.y*2.)+l*3.3; g.y+=K*ph; float2 i=floor(g), f=fract(g)-.5; float2 id=float2(i.x,md(i,float2(K)).y);
    float2 rr=h2(id+l*23.); f-=(rr-.5)*.62+.10*float2(sin(a*2.+rr.x*TAU),0); float sz=mix(.10,.055,z)*(.6+.8*rr.y); float d=length(f);
    float m=smoothstep(sz,sz*mix(.2,.0,z),d)*step(.25,h1(id+l*5.)); c=mix(c,mix(float3(1),P.ground*1.25,.35),m*mix(.55,.80,z)); }
  return c;
}

// 7 Fireflies over a night meadow
float3 fireflies(float2 p, float ph){ float a=TAU*ph;
  float3 c=mix(float3(.05,.17,.18),float3(.008,.03,.065),smoothstep(-.2,.5,p.y)); float2 m=p-float2(-.45,.30); float r=length(m);
  c+=stars(p,ph,.09)*smoothstep(.0,.35,p.y); c+=float3(.35,.55,.50)*(.40*exp(-r*3.4)); c=mix(c,float3(.95,1.,.90),smoothstep(.050,.048,r));
  for(int i=0;i<5;i++){ float z=i/4.; float n=mix(16.,3.4,z);
    float hy=mix(.02,-.30,z)+.05*fbm(float2(p.x*3.+i*9.,1.),BIG,5);
    float3 lc=mix(float3(.045,.15,.16),float3(.004,.014,.020),pow(z,.7));
    float can=.16+.20*(1-z)+.17*fbm(float2(p.x*(4.-2.*z)+i*4.+.02*sin(a),i*2.),BIG,7)-.10*z; // tree tops
    float tx=p.x*n+i*2.7+.1*sin(p.y*5.+i); float id=floor(tx), w=.05+.09*h1(float2(id,i)); 
    float trunk=smoothstep(w+.02,w,abs(fract(tx)-.5-(h1(float2(id,i+4.))-.5)*.5))*step(.35,h1(float2(id,i+8.)));
    float mass=i<2?smoothstep(.004,-.004,p.y-can+.18*(i==1)):0.;
    float k=max(mass,max(trunk*step(1.,float(i))*smoothstep(-.6,.5,1.-z*1.),smoothstep(.004,-.004,p.y-hy))); if(i>=2) k=max(trunk*(i<4?1.:0.),smoothstep(.004,-.004,p.y-hy));
    c=mix(c,lc,k); float mist=fbm(float2(p.x*2.+4.*ph*(i%2?1.:-1.),p.y*5.+i*3.),float2(4,BIG.y),4); c+=float3(.05,.16,.14)*mist*exp(-abs(p.y-hy-.05)*9.)*(1-z)*.8; }
  for(int j=0;j<44;j++){ float2 q=h2(float2(j,3.)), w=h2(float2(j,9.)); int k1=1+int(w.x*2.), k2=1+int(w.y*3.); float z=h1(float2(j,17.));
    float2 o=float2((q.x-.5)*1.9,mix(-.42,.12,q.y))+float2(.09*sin(a*k1+w.x*40.)+.04*sin(a*k2+w.y*30.),.045*cos(a*k2+w.x*20.)+.03*sin(a*k1+j));
    float b=pow(.5+.5*sin(a*(2+int(w.y*4.))+w.x*60.),2.5); float sz=mix(.0022,.0062,z*z); float d=length(p-o);
    c+=mix(float3(.75,1.,.32),float3(1.,.82,.35),w.y)*b*(1.5*exp(-d*d/(sz*sz))+.20*exp(-d/(sz*6.))); }
  for(int k=0;k<3;k++){ float n=70.-16.*k; float tx=p.x*n+k*9.; for(int e=-1;e<=1;e++){ float id=floor(tx)+e; float rr=h1(float2(id,k*5.)); float ht=(.10+.10*rr)*(1.+.2*k); float yy=(p.y+.53)/ht; if(yy>1||yy<0) continue;
      float bend=(rr-.5)*1.7*yy*yy+(.55*sin(a+id*.13)+.25*sin(2*a+id*.4))*yy*yy; float d=abs(tx-id-.5-bend); c=mix(c,float3(.003,.012,.014)+float3(.02,.06,.035)*yy*(1-.3*k),smoothstep(.0,-.10,d-.42*(1-yy))); } }
  return c;
}

// 8 Rainy window over city lights
float3 city(float2 p, float ph, float b){
  float3 c=mix(float3(.075,.045,.085),float3(.012,.022,.055),smoothstep(-.4,.45,p.y)); float a=TAU*ph;
  for(int i=0;i<46;i++){ float2 q=h2(float2(i,1.)), w=h2(float2(i,7.)); float2 o=float2((q.x-.5)*2.1,mix(-.42,.30,pow(q.y,1.5))); float r=mix(.018,.062,w.x);
    if(i%6==0){ o.y=-.30-.07*w.y; o.x=fract(q.x+ph*(i%12==0?1.:-1.))*2.6-1.3; }
    float d=length(p-o); float3 k=w.y<.42?float3(1.,.56,.20):(w.y<.62?float3(1.,.22,.16):(w.y<.80?float3(.25,.75,.85):float3(.95,.85,.75)));
    float disc=smoothstep(r+b,r-b*.6,d)*(.72+.4*smoothstep(r*.5,r,d)); c+=k*disc*(.20+.34*q.y)*(.85+.15*sin(a*(1+i%3)+i)); }
  return c;
}
float3 rain(float2 p, float ph){ float a=TAU*ph; float2 n=0; float clear=0, hi=0;
  for(int l=0;l<3;l++){ float sc=16.+13.*l; float2 g=p*sc+l*7.7; float2 i=floor(g), f=fract(g)-.5, rr=h2(i+l*31.); f-=(rr-.5)*.5; f.x*=1.08;
    float life=.55+.45*sin(a+rr.x*50.); float R=(.12+.26*pow(rr.y,2.))*life; float d=length(f); if(rr.x+.1*l<.72&&d<R){ float2 v=f/R; float z=sqrt(1-dot(v,v)); n+=v*(1-z*.5)*.9; clear=max(clear,smoothstep(1.,.86,d/R)); hi+=smoothstep(.34,.0,length(v-float2(-.4,.45)))*.35; } }
  for(int l=0;l<3;l++){ float nx=7.+4.*l, ny=1.5+.5*l; float gx=p.x*nx+l*.37, id=floor(gx); float2 rr=h2(float2(id,l*13.+2.)); int K=1+int(rr.x*2.99);
    float yy=p.y*ny+K*ph+rr.y+.10*sin(a*3.*1.+rr.x*40.)*.5; float row=md(float2(floor(yy)),float2(K)).x, f=fract(yy); float2 r3=h2(float2(id*3.+row,l+50.)); if(r3.x<.30) continue;
    float x=fract(gx)-.5-(r3.y-.5)*.42-.07*sin(p.y*17.+rr.x*30.)*smoothstep(.15,.5,f); float2 v=float2(x,(f-.15)*nx/ny); v.y*=v.y>0?.62:1.; float R=.15+.07*r3.x; float d=length(v);
    if(d<R){ float2 u=v/R; n=u*(1-.5*sqrt(1-dot(u,u)))*1.1; clear=max(clear,smoothstep(1.,.88,d/R)); hi+=smoothstep(.32,.0,length(u-float2(-.35,.45)))*.5; }
    else if(f>.15){ float w=.075*(1-(f-.15)/.85); float t=smoothstep(w,w*.4,abs(x)); clear=max(clear,t*.75*(1-f)); n.x+=x*3.*t*(1-f);
      float2 bd=float2(x,(fract(yy*14.)-.5)*nx/ny/14.); float br=.05*h1(float2(floor(yy*14.),id))*(1-f); if(length(bd)<br){ n+=bd/br*.7; clear=1; } } }
  float3 c=mix(city(p,ph,.035)*.86+.012,city(p-n*.42,ph,.006)*1.12,clear); c+=hi*float3(.55,.62,.75)*clear;
  return c*1.25;
}

// 9 Neon drive
float3 neon(float2 p, float ph){ float hz=-.06; float3 c;
  float3 sky=mix(float3(.62,.08,.42),float3(.05,.02,.16),smoothstep(-.06,.42,p.y)); sky+=stars(p,ph,.10)*smoothstep(.1,.4,p.y);
  float2 s=p-float2(0,.135); float r=length(s); float3 sc=mix(float3(1.,.12,.48),float3(1.,.82,.25),smoothstep(-.2,.24,s.y));
  float bar=fract(s.y*17.+2.*ph); float cut=s.y>.06?1.:smoothstep(.0,.05,bar-mix(.62,.05,smoothstep(-.24,.07,s.y))); 
  sky+=float3(1.,.18,.45)*.50*exp(-max(r-.24,0.)*6.); sky=mix(sky,sc*1.15,smoothstep(.2415,.2395,r)*cut);
  for(int i=0;i<2;i++){ float x=abs(p.x)*(3.2-i)+i*17.; float side=smoothstep(.10,.62,abs(p.x)); float seg=x*2.; float h0=h1(float2(floor(seg)+(p.x<0?90.:0.),i)), h9=h1(float2(floor(seg)+1.+(p.x<0?90.:0.),i)); float y=hz+side*(.05+.20*mix(h0,h9,fract(seg)))*(1.-.35*i);
    float d=y-p.y; float3 mc=mix(float3(.10,.02,.20),float3(.03,.01,.09),float(i)); sky=mix(sky,mc+float3(.10,.5,.8)*.12*smoothstep(.2,.0,d),smoothstep(-.001,.001,d)); sky+=mix(float3(.15,.85,1.),float3(1.,.2,.8),float(i))*exp(-abs(d)*260.)*side*.9; }
  if(p.y>hz) c=sky; else { float dep=hz-p.y; float z=.32/dep, x=p.x*z*1.0; float zz=z*1.6+12.*ph; 
    c=mix(float3(.035,.008,.085),float3(.40,.05,.32),exp(-dep*9.));
    float px=.0011*z*3.; float lx=abs(fract(x*1.6+.5)-.5)/1.6, lz=abs(fract(zz+.5)-.5)/1.6; float wx=.010+px, wz=.012+px*z*2.2;
    float fade=exp(-z*.10); float road=smoothstep(.98,.94,abs(x)); 
    float gl=(exp(-lx*lx/(wx*wx))*min(1.,.02/wx*1.3)+exp(-lz*lz/(wz*wz))*min(1.,.03/wz))*(1-road); c+=mix(float3(.95,.15,.85),float3(.15,.80,1.),smoothstep(0.,4.,abs(x)))*gl*(.35+.9*fade);
    c=mix(c,float3(.018,.008,.040)+float3(.65,.10,.35)*.35*exp(-dep*6.),road); c+=float3(.20,.95,1.)*exp(-pow((abs(x)-.96)/(.016+px),2.))*1.2; float dash=step(fract(zz*.5),.45)*exp(-pow(x/(.018+px),2.)); c+=float3(1.,.85,.5)*dash*fade;
    c+=sc*.35*exp(-pow(p.x/(.16+dep*.30),2.))*exp(-dep*4.5)*(.6+.4*vn(float2(p.x*30.,dep*120.+16.*ph),float2(BIG.x,16))); }
  return c;
}

// 10 Warp
float3 warp(float2 p, float ph){ p+=.02*float2(sin(TAU*ph),cos(TAU*ph)); float r=length(p)+1e-4, an=atan2(p.y,p.x)/TAU+.5; float lr=log(r);
  float f=fbm(float2(an*8.+lr*1.0*0.,-lr*1.6+4.*ph),float2(8,4),6), f2=fbm(float2(an*8.+3.,-lr*1.1+4.*ph+1.),float2(8,4),5);
  float3 c=mix(float3(.010,.014,.05),float3(.10,.13,.50),smoothstep(.35,.8,f)*.8); c+=float3(.48,.10,.55)*smoothstep(.45,.85,f2)*.6; c*=smoothstep(.0,.35,r)*.9+.1; c+=float3(.55,.75,1.)*(.55*exp(-r*11.)+.10*exp(-r*3.));
  for(int l=0;l<13;l++){ float n=18.+l*6.; float g=an*n+l*.31*0.; float id=floor(g); float2 rr=h2(float2(id,l*7.+1.)); int k=2+int(rr.y*3.); float z=fract(rr.x*7.3+l*.17-ph*k); float R=.045/(z*z*.9+.018)-.035; float len=.05+R*.42; 
    float t=(r-R)/len; if(t<0||t>1) continue; float d=abs(fract(g)-.5-(h1(float2(id,l+90.))-.5)*.5)/n*TAU*r; float w=.0008+.0024*r; float b=smoothstep(0.,.75,t)*smoothstep(1.,.94,t)*smoothstep(.93,.60,z); c+=mix(float3(.55,.75,1.),float3(1.,.78,.92),rr.y)*b*exp(-d*d/(w*w))*1.35; }
  return c;
}

// 11 Lava
float3 lava(float2 p, float ph){ float a=TAU*ph; float2 q=p*3.1; q+=.30*float2(sin(q.y*1.3+a),cos(q.x*1.1-a)); q.y+=2.*ph*1.; 
  float2 per=float2(BIG.x,2.*1.); per.y=8.; q.y=p.y*3.1+.30*cos(p.x*3.4-a)+8.*ph*.0+.12*sin(a); per=BIG;
  float2 w=float2(fbm(q*1.7+5.,BIG,4),fbm(q*1.7+25.,BIG,4))-.5; q+=w*.55; float2 i=floor(q), f=fract(q); float2 mr=0; float md1=9; float2 mg=0;
  for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++){ float2 g=float2(x,y), rr=h2(i+g); float2 o=.5+.32*sin(a+TAU*rr); float2 v=g+o-f; float d=dot(v,v); if(d<md1){md1=d;mr=v;mg=g;} }
  float e=9; for(int y=-2;y<=2;y++) for(int x=-2;x<=2;x++){ float2 g=mg+float2(x,y), rr=h2(i+g); float2 o=.5+.32*sin(a+TAU*rr); float2 v=g+o-f; if(dot(mr-v,mr-v)>1e-5) e=min(e,dot(.5*(mr+v),normalize(v-mr))); }
  float tex=fbm(q*7.,BIG,6), big=fbm3(float3(p*1.8,3.*ph),float3(BIG,3),4); float heat=smoothstep(.25,.75,big); e+=(tex-.5)*.07;
  float width=mix(.018,.095,heat); float core=smoothstep(width,.0,e), halo=exp(-max(e,0.)*mix(17.,6.5,heat));
  float3 crust=mix(float3(.010,.008,.012),float3(.085,.060,.062),smoothstep(.3,.75,tex))*(.6+.9*smoothstep(.0,.35,e));
  float3 c=crust+float3(1.,.13,.02)*halo*(.35+.85*heat); c=mix(c,mix(float3(1.,.24,.03),float3(1.5,.95,.32),core*(.5+.7*fbm(q*4.+float2(sin(a),cos(a))*.3,BIG,4))),core);
  for(int l=0;l<3;l++){ float sc=6.+5.*l; float2 g=p*sc; int K=6+4*l; g.y-=K*ph; g.x+=.4*sin(a+p.y*4.+l); float2 ii=floor(g), ff=fract(g)-.5; float2 id=float2(ii.x,md(ii,float2(K)).y), rr=h2(id+l*9.); float d=length(ff-(rr-.5)*.6); c+=float3(1.6,.62,.15)*exp(-d*d/(.0016+.001*l))*step(.72,rr.x)*(.5+.5*sin(a*3.+rr.y*30.)); }
  return c;
}

// 12 Ringed planet
float3 planet(float2 p, float ph){ float a=TAU*ph; float3 c=float3(.006,.008,.022)+stars(p,ph,.16);
  float neb=fbm(p*2.2+float2(3.+.05*sin(a),8.),BIG,7), n2=fbm(p*3.1+float2(14.,2.+.05*cos(a)),BIG,6); c+=float3(.16,.05,.24)*smoothstep(.42,.85,neb)*1.1+float3(.02,.13,.20)*smoothstep(.45,.85,n2);
  float2 o=float2(.20,.015); float R=.255; float ti=-.36; float2x2 rot=float2x2(cos(ti),-sin(ti),sin(ti),cos(ti)); float2 q=rot*(p-o)/R; float3 L=normalize(float3(-.75,.35,.55)); float rr=length(q);
  float2 rq=float2(q.x,q.y/.27); float rad=length(rq); float dens=(rad>1.32&&rad<2.45)?(.25+.75*vn(float2(rad*26.,3.),BIG))*(.55+.45*vn(float2(rad*90.,8.),BIG))*smoothstep(1.32,1.38,rad)*smoothstep(2.45,2.38,rad)*(1-.92*smoothstep(.035,.02,abs(rad-1.98))):0.;
  dens*=.92; float3 rc=mix(float3(.95,.78,.60),float3(.62,.52,.66),smoothstep(1.4,2.4,rad)); 
  float2 ll=normalize(float2(-.8,-.30)); float al=dot(rq,ll), pe=abs(dot(rq,float2(-ll.y,ll.x))); float shd=al<0?smoothstep(.90,1.08,pe):1.; rc*=.10+.95*shd; rc*=.92+.08*sin(atan2(rq.y,rq.x)*3.+a);
  if(rr<1.0){ float z=sqrt(1-rr*rr); float3 n=float3(q,z); float3 v=float3(n.x,n.y*.96+n.z*.26,n.z*.96-n.y*.26); float lon=atan2(v.x,v.z)/TAU, lat=v.y;
    float w=fbm(float2(lon*12.+4.*ph,lat*6.),float2(4,BIG.y),5)-.5, w2=fbm(float2(lon*24.+8.*ph,lat*22.),float2(8,BIG.y),5)-.5; float b=lat*5.2+w*.85+w2*.35;
    float k=.5+.5*sin(b*2.6), k2=.5+.5*sin(b*6.1+1.); float3 s=mix(float3(.78,.42,.28),float3(.98,.84,.64),k); s=mix(s,float3(.52,.24,.27),k2*.42); s=mix(s,float3(.45,.45,.62),smoothstep(.62,1.,abs(lat))*.7);
    float df=max(dot(n,L),0.); float3 pc=s*(pow(df,.8)*1.25+.012); float shr=length(float2(q.x+.18,(q.y+.32*z+.03)/.27)); pc*=1-.5*smoothstep(1.32,1.4,shr)*smoothstep(2.4,2.3,shr)*step(q.y,.1); pc+=float3(1.,.62,.42)*pow(1-z,3.)*df*.8;
    c=mix(c,pc,smoothstep(1.,.994,rr)); } else c+=float3(.85,.50,.36)*exp(-(rr-1)*11.)*.32*smoothstep(-.7,.9,dot(normalize(q),L.xy));
  if(!(rr<1.0&&q.y>0)) c=mix(c,rc,dens); 
  float2 mo=float2(-.50+.05*cos(a),.20+.02*sin(a)); float2 mq=(p-mo)/.034; float mr=length(mq); if(mr<1.05){ float3 n=float3(mq,sqrt(max(1-mr*mr,0.))); float3 s=float3(.62,.64,.70)*(.55+.7*fbm(mq*2.4+9.,BIG,5))*(max(dot(n,L),0.)*1.2+.01); c=mix(c,s,smoothstep(1.03,.97,mr)); }
  return c;
}

// 13 Contours: layers of cut paper
float topo(float2 p, float ph){ float a=TAU*ph; float2 q=p*1.45+.10*float2(sin(a),cos(a)); return .72*vn3(float3(q*1.15+4.,2.*ph),float3(BIG,2))+.28*vn3(float3(q*2.4+9.,2.*ph+.5),float3(BIG,2)); }
float3 contour(float2 p, float ph){ const float3 K[9]={float3(.020,.060,.120),float3(.030,.130,.200),float3(.045,.240,.290),float3(.140,.390,.390),float3(.480,.600,.480),float3(.900,.760,.520),float3(.930,.520,.310),float3(.800,.260,.240),float3(.480,.110,.220)};
  float h=topo(p,ph), s1=topo(p+float2(-.010,.016),ph), s2=topo(p+float2(-.026,.040),ph); float gr=fbm(p*60.,BIG,3); float3 c=K[0];
  for(int i=1;i<9;i++){ float t=.17+.078*i; c*=1-.42*smoothstep(-.016,.016,s1-t)*1.; c*=1-.30*smoothstep(-.04,.04,s2-t); float m=smoothstep(-.0016,.0016,h-t); float lip=smoothstep(.010,.0,h-t)*.16; c=mix(c,K[i]*(.93+.14*gr)+lip,m); }
  return c;
}

// 14 Blocks
float bh(float2 i, float ph){ float a=TAU*ph; return 1.5+.62*sin(a+dot(i,float2(.31,.19)))+.45*sin(a*2.-dot(i,float2(-.17,.37))+1.)+.55*(h1(i)-.5)*(1+.5*sin(a+h1(i+5.)*TAU)); }
float3 blocks(float2 p, float ph){ float3 d=normalize(float3(-1,-1.05,-1)), r=normalize(cross(float3(0,1,0),d)), u=cross(d,r); float3 ro=(r*-p.x+u*p.y)*11.5; ro-=d*((ro.y-3.4)/d.y); 
  float2 i=floor(ro.xz), st=sign(d.xz), inv=1/abs(d.xz); float2 tm=select(ro.xz-i,i+1-ro.xz,st>0)*inv; float t=0; float3 n=float3(0,1,0); float h=0; float3 x=ro;
  for(int k=0;k<40;k++){ h=bh(i,ph); if((ro+d*t).y<=h&&k>0){ x=ro+d*t; break; } float te=min(tm.x,tm.y); float tt=(h-ro.y)/d.y; if(tt<=te){ t=max(tt,t); n=float3(0,1,0); x=ro+d*t; break; } t=te; if(tm.x<tm.y){ tm.x+=inv.x; i.x+=st.x; n=float3(1,0,0);} else { tm.y+=inv.y; i.y+=st.y; n=float3(0,0,1);} }
  float g=clamp((h-.35)/2.5,0.,1.); float3 b=mix(float3(.07,.06,.24),float3(.40,.12,.50),smoothstep(0.,.4,g)); b=mix(b,float3(.98,.36,.33),smoothstep(.32,.66,g)); b=mix(b,float3(1.,.80,.50),smoothstep(.64,.97,g));
  float2 f=fract(x.xz); float3 c; if(n.y>.5){ float ao=1; ao*=1-.45*clamp(bh(i+float2(1,0),ph)-h,0.,1.)*smoothstep(.45,1.,f.x); ao*=1-.45*clamp(bh(i+float2(0,1),ph)-h,0.,1.)*smoothstep(.45,1.,f.y); ao*=1-.35*clamp(bh(i-float2(1,0),ph)-h,0.,1.)*smoothstep(.55,0.,f.x); ao*=1-.35*clamp(bh(i-float2(0,1),ph)-h,0.,1.)*smoothstep(.55,0.,f.y);
    float ed=min(min(f.x,1-f.x),min(f.y,1-f.y)); c=b*1.12*ao; c+=b*.35*smoothstep(.045,.0,ed); } else { float dd=h-x.y; c=b*(n.x>.5?.52:.27)*mix(1.,.38,smoothstep(.0,2.,dd)); c+=b*.25*smoothstep(.035,.0,dd); }
  return c;
}

// 15 Ember: warm smoke and rising sparks (Claude set)
float3 ember(float2 p, float ph){ float a=TAU*ph; float2 q=p*1.6; float2 w=float2(fbm3(float3(q+3.,2.*ph),float3(BIG,2),4),fbm3(float3(q+17.,2.*ph+1.),float3(BIG,2),4))-.5; 
  float n=fbm3(float3(q*float2(1.4,.9)+w*2.6+float2(0,.15*sin(a)),2.*ph),float3(BIG,2),6); float base=exp(-pow(length((p-float2(0,-.52))*float2(.75,1.)),2.)*2.4);
  float v=n*1.25+base*.40-.46; float3 c=mix(float3(.030,.012,.014),float3(.30,.085,.055),smoothstep(.0,.35,v)); c=mix(c,float3(.86,.36,.22),smoothstep(.25,.62,v)); c=mix(c,float3(1.,.78,.56),smoothstep(.55,.95,v)); c+=float3(.55,.20,.10)*base*.35;
  for(int l=0;l<6;l++){ float z=l/5.; float sc=mix(15.,3.6,z); int K=int(round(mix(.030,.085,z)*sc*20.)); float2 g=p*sc; g.y-=K*ph; g.x+=.45*sin(a*(1+l%2)+p.y*3.+l*2.)+l*5.1; float2 i=floor(g), f=fract(g)-.5; float2 id=float2(i.x,md(i,float2(K)).y), rr=h2(id+l*13.); f-=(rr-.5)*.6; float d=length(f); float sz=mix(.040,.030,z)*(.5+rr.y); float tw=.6+.4*sin(a*(2+int(rr.x*4.))+rr.y*40.);
    c+=float3(1.,.62,.34)*step(.52,h1(id+l*3.))*tw*(1.6*exp(-d*d/(sz*sz))+.22*exp(-d/(sz*3.2)))*smoothstep(.55,-.45,p.y); }
  return c;
}

// 16 Clay: soft shapes meeting and parting (Claude set)
constant float3 CK[6]={float3(.80,.36,.24),float3(.93,.82,.68),float3(.72,.27,.20),float3(.90,.58,.42),float3(.55,.60,.48),float3(.84,.42,.30)};
float clayD(float3 x, float ph, thread float3& col, bool want){ float a=TAU*ph; float e=1e-12; float3 k=0; float sum=0;
  for(int i=0;i<6;i++){ float f=i; float2 rr=h2(float2(i,4.)); int m=1+i%2; float3 o=float3(1.55*sin(a*(i%2?1.:-1.)+f*1.05),.62*sin(a*m+f*2.1),.55*cos(a+f*1.7)); float d=length(x-o)-(.44+.26*rr.x); 
    e+=exp(-d*8.); if(want){ float w=exp(-max(d,0.)*9.-d*2.); k+=CK[i]*w; sum+=w; } }
  if(want) col=k/max(sum,1e-4); return -log(e)/8.; }
float3 clay(float2 p, float ph){ float3 ro=float3(0,.15,5.2), d=normalize(float3(p,-1.75)); float3 L=normalize(float3(-.55,.85,.62)); float3 bg=mix(float3(.80,.64,.52),float3(.95,.88,.78),smoothstep(-.55,.55,p.y+.25*p.x)); float t=2.6; float3 k; float near=9; bool hit=false;
  for(int i=0;i<110;i++){ float s=clayD(ro+d*t,ph,k,false); near=min(near,s); if(s<.0012){hit=true;break;} t+=s*.7; if(t>8.) break; }
  hit=hit||t<8.; // grazing rays run out of steps right at the edge
  if(!hit){ float3 y=ro+d*((-1.9-ro.z)/d.z); float s=clayD(float3(y.xy,-1.2)+L*1.0,ph,k,false); return bg*(1-.30*smoothstep(.9,-.35,s)); }
  float3 x=ro+d*t; clayD(x,ph,k,true); float2 e=float2(.002,-.002); float3 z; float3 n=normalize(e.xyy*clayD(x+e.xyy,ph,z,false)+e.yyx*clayD(x+e.yyx,ph,z,false)+e.yxy*clayD(x+e.yxy,ph,z,false)+e.xxx*clayD(x+e.xxx,ph,z,false));
  float fine=fbm(x.xy*13.+x.z*7.,BIG,4)-.5; n=normalize(n+fine*.10); float sh=1, tt=.05; for(int i=0;i<18;i++){ float s=clayD(x+L*tt,ph,z,false); sh=min(sh,.5+.5*s/(.16*tt)); if(sh<0) break; tt+=clamp(s,.04,.25); } sh=max(sh,0.); sh=sh*sh*(3-2*sh);
  float ao=clamp(clayD(x+n*.22,ph,z,false)/.22,0.,1.); float df=clamp(dot(n,L)*.75+.25,0.,1.); float3 c=k*(df*sh*float3(1.16,1.05,.94)+(.34+.22*n.y)*ao*float3(.86,.80,.92)); c+=k*float3(.55,.18,.10)*pow(1-max(dot(n,-d),0.),2.5)*.55; c+=pow(max(dot(n,normalize(L-d)),0.),24.)*.10*sh; return c;
}

// 17 Night shift: a small clay helper watching code write itself (Claude set)
float rbox(float2 p, float2 b, float r){ float2 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,q.y),0.)-r; }
float3 nightshift(float2 p, float ph){ float a=TAU*ph; const float3 CO[5]={float3(.92,.50,.35),float3(.95,.86,.74),float3(.50,.47,.52),float3(.58,.70,.55),float3(.62,.62,.86)};
  float3 c=mix(float3(.055,.030,.055),float3(.014,.014,.036),smoothstep(-.4,.5,p.y)); float n=fbm3(float3(p*1.5,2.*ph),float3(BIG,2),5); c+=float3(.30,.10,.07)*smoothstep(.35,.8,n)*.35; c+=float3(.75,.30,.18)*.30*exp(-dot(p*float2(.8,1.2),p*float2(.8,1.2))*2.6);
  for(int i=0;i<16;i++){ float2 q=h2(float2(i,2.)); float2 o=float2((q.x-.5)*2.+.03*sin(a+i),(q.y-.5)*1.05+.03*cos(a*(1+i%2)+i)); float r=.02+.05*h1(float2(i,5.)); c+=mix(float3(.9,.42,.25),float3(.45,.40,.80),q.x)*.055*smoothstep(r+.02,r-.015,length(p-o)); }
  float2 w=p-float2(0,-.045+.004*sin(a)); float2 half_=float2(.50,.285); 
  // the helper, peeking over the window
  float2 hp=w-float2(.27+.015*sin(a),half_.y+.030+.012*sin(2*a)); float2 hs=hp*float2(1.,1.12); float hr=length(hs)-.085-.004*sin(hp.x*30.+a)*.4; float hm=smoothstep(.0015,-.0015,hr); 
  if(hr<.1){ float lt=clamp(.62+4.2*hp.y-2.2*hp.x,0.,1.3); float3 hc=float3(.86,.42,.28)*(.35+.80*lt); hc+=float3(1.,.6,.4)*.18*smoothstep(-.02,.0,hr); float bl=smoothstep(.0,.012,abs(fract(ph*4.+.37)-.5)-.0)*1.; float look=.010*sin(a); for(int s=-1;s<=1;s+=2){ float2 ey=(hp-float2(s*.030+look-.008,.018))/float2(1,max(bl,.12)); hc=mix(hc,float3(.07,.025,.03),smoothstep(.0112,.0095,length(ey))); hc=mix(hc,float3(1),smoothstep(.0038,.0028,length(hp-float2(s*.030+look-.011,.022)))*bl); } c=mix(c,hc,hm); }
  float sd=rbox(w-float2(.0,-.018),half_,.03); c*=1-.55*exp(-max(sd,0.)*16.); float b=rbox(w,half_,.024); float m=smoothstep(.001,-.001,b);
  float3 t=float3(.050,.038,.050)+float3(.05,.022,.018)*smoothstep(-.3,.3,w.y); float2 g=w-float2(-half_.x,half_.y); if(g.y>-.045) t+=.022; for(int i=0;i<3;i++) t=mix(t,i==0?float3(.86,.36,.26):(i==1?float3(.88,.66,.36):float3(.52,.66,.46)),smoothstep(.0068,.0054,length(g-float2(.026+.022*i,-.0225))));
  const int N=20; float T=ph*N, cur=floor(T), fr=T-cur; float lh=.0335; float scroll=smoothstep(0.,.16,fr); float bot=-half_.y+.040; 
  for(int j=0;j<15;j++){ float y=bot+(j-1+scroll)*lh; if(j==0) y=bot; float ln=cur-j; float id=md(float2(ln),float2(N)).x; float yy=w.y-y; if(abs(yy)>lh*.5||y>half_.y-.062) continue; float2 r0=h2(float2(id,3.)); float x=-half_.x+.045+.032*floor(r0.x*3.99); int words=2+int(r0.y*4.99); if(r0.x>.93) words=0; float typed=j==0?smoothstep(.14,.16,fr)*(fr-.14)/.74*.80:9.; float end=x; 
    for(int k=0;k<words;k++){ float2 rw=h2(float2(id*7.+k,11.)); float len=.028+.115*rw.x; float s0=x, s1=min(x+len,-half_.x+.045+typed); if(s1>s0+.004){ float d=rbox(float2(w.x-(s0+s1)*.5,yy),float2((s1-s0)*.5,.0062),.0062); t=mix(t,CO[int(rw.y*4.99)]*.92,smoothstep(.0008,-.0008,d)); end=s1; } x+=len+.014; }
    if(j==0){ float on=fr>.14&&fr<.90?1.:step(.5,fract(ph*N*2.)); float d=rbox(float2(w.x-end-.012,yy),float2(.0052,.0115),.0015); t=mix(t,float3(1.,.62,.44),smoothstep(.0008,-.0008,d)*on); t+=float3(.9,.4,.25)*.10*exp(-length(float2(w.x-end-.012,yy))*28.)*on; } }
  t+=float3(1.,.70,.55)*.20*smoothstep(-.0022,-.0002,b); c=mix(c,t,m); return c;
}

// 18 Orb: a calm sphere of sky (ChatGPT set)
float3 orb(float2 p, float ph){ float a=TAU*ph; float3 c=mix(float3(.045,.10,.20),float3(.012,.025,.075),smoothstep(-.5,.5,p.y)); c+=float3(.05,.12,.22)*fbm3(float3(p*1.6+4.,2.*ph),float3(BIG,2),5); float R=.265*(1+.022*sin(a*2.)); float2 q=p-float2(0,.01*sin(a)); float r=length(q)/R; c+=float3(.22,.52,.95)*(.55*exp(-max(r-1,0.)*2.6)+.25*exp(-max(r-1,0.)*9.));
  for(int i=1;i<4;i++){ float w=1.+.16*i+.035*sin(a*2.-i*1.1); c+=float3(.35,.62,1.)*.10/i*exp(-pow((r-w)/.012,2.)); }
  if(r<1.02){ float z=sqrt(max(1-r*r,0.)); float3 n=float3(q/R,z); float2 s=n.xy*(1.35-.45*z); float2 w=float2(fbm3(float3(s*1.6+2.,2.*ph),float3(BIG,2),4),fbm3(float3(s*1.6+12.,2.*ph+.7),float3(BIG,2),4))-.5; float cl=fbm3(float3(s*1.5+w*2.4+float2(.25*sin(a),7.),2.*ph),float3(BIG,2),6); float k=smoothstep(.40,.72,cl+.14*n.y);
    float3 s1=mix(float3(.05,.26,.88),float3(.36,.72,1.),smoothstep(-.9,.7,n.y)); s1=mix(s1,float3(.97,.99,1.),k); s1*=.70+.38*z+.14*n.y; s1+=float3(.6,.85,1.)*pow(1-z,3.)*.75; s1+=smoothstep(.40,.0,length(n.xy-float2(-.36,.50)))*.16; c=mix(c,s1,smoothstep(1.,.988,r)); }
  return c;
}

// 19 Twins: two suns circling each other (Gemini set)
float3 twins(float2 p, float ph){ float a=TAU*ph; float2 o=float2(.25*cos(a),.115*sin(a)); float da=length(p-o), db=length(p+o); 
  float2 q=p*1.7; float sw=.55*exp(-da*3.)-.55*exp(-db*3.)*-1.; float2 qs=float2(q.x*cos(sw)-q.y*sin(sw),q.x*sin(sw)+q.y*cos(sw)); float2 w=float2(fbm3(float3(qs+2.,2.*ph),float3(BIG,2),5),fbm3(float3(qs+21.,2.*ph+1.),float3(BIG,2),5))-.5; float n=fbm3(float3(qs*1.3+w*2.2+6.,2.*ph),float3(BIG,2),6);
  float3 c=float3(.010,.012,.045); float3 h=mix(float3(.10,.28,.95),float3(.75,.24,.66),smoothstep(-.6,.6,p.x*.8+.5*(n-.5)+.25*p.y)); c+=h*pow(smoothstep(.28,.86,n),1.6)*.85; c+=float3(.45,.65,1.)*pow(1-abs(2*n-1),14.)*.18; c+=stars(p,ph,.14);
  float br=exp(-pow(abs(dot(p,normalize(float2(-o.y,o.x))))*14.,2.))*smoothstep(length(o)*1.05,0.,length(p)); c+=float3(.75,.60,1.)*br*.22*(.5+n);
  c+=float3(.42,.66,1.)*(.030/(da+.012)*exp(-da*3.2)+.9*exp(-da*da*900.)); c+=float3(1.,.52,.62)*(.026/(db+.012)*exp(-db*3.2)+.9*exp(-db*db*1200.)); c=mix(c,float3(1.15,1.2,1.3),smoothstep(.040,.030,da)); c=mix(c,float3(1.3,1.12,1.08),smoothstep(.033,.024,db)); return c;
}

// 3D shapes
float2 rot(float2 v, float a){ float c=cos(a), s=sin(a); return float2(c*v.x-s*v.y,s*v.x+c*v.y); }
float rb(float3 p, float3 b, float r){ float3 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float cy(float3 p, float r, float h, float k){ float2 q=float2(length(p.xz)-r+k,abs(p.y)-h+k); return min(max(q.x,q.y),0.)+length(max(q,0.))-k; }
float el(float3 p, float3 r){ float a=length(p/r), b=length(p/(r*r)); return a*(a-1)/max(b,1e-4); }
float seg(float3 p, float3 a, float3 b, float r){ float3 v=b-a, w=p-a; return length(w-v*clamp(dot(w,v)/dot(v,v),0.,1.))-r; }
float2 un(float2 a, float2 b){ return a.x<b.x?a:b; }

// 20 Koi pond, seen from above. Each fish's body follows the path its head swam.
float2 swim(int k, float ph){ float a=TAU*(ph*(k%2?1.:-1.)+h1(float2(k,2.))); float2 q=h2(float2(k,6.)); return float2((q.x-.5)*.55,(q.y-.5)*.25)+float2((.40+.22*q.y)*cos(a),(.20+.12*q.x)*sin(a))+.05*float2(sin(a*3.+k),cos(a*2.-k)); }
float3 koi(float2 p, float ph){ float a=TAU*ph; float2 q=p*2.6; float ca=0; float2 w=q; for(int i=0;i<4;i++){ w+=.36*float2(sin(w.y*1.6+a+i*1.3),cos(w.x*1.7-a+i*2.1)); ca+=1./(1.+17.*abs(sin(w.x*1.2+i)*cos(w.y*1.1-i))); }
  float rip=0; for(int i=0;i<5;i++){ float2 o=(h2(float2(i,33.))-.5)*float2(1.7,.9); float z=fract(ph*2.+i*.2); float r=length(p-o); rip+=sin((r-z*.32)*120.)*exp(-pow((r-z*.32)*26.,2.))*(1-z)*smoothstep(0.,.1,z); }
  float peb=fbm(p*9.,BIG,5); float2 cg=p*17.; float2 ci=floor(cg); float sd=1; for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++){ float2 g=ci+float2(x,y); float2 o=g+.5+(h2(g)-.5)*.7; sd=min(sd,length((cg-o)*float2(1.,1.2))-.30-.16*h1(g+4.)); }
  float3 c=mix(float3(.012,.085,.090),float3(.020,.17,.16),peb)*(1+.55*smoothstep(.10,-.12,sd)); c+=float3(.12,.42,.36)*pow(ca/4.,2.)*.95; c*=1+rip*.35;
  for(int pass=0;pass<2;pass++) for(int k=0;k<7;k++){ float sz=.72+.5*h1(float2(k,12.)); float2 off=pass==0?float2(.022,-.034):float2(0); float2 pp=p-off+.004*float2(sin(p.y*30.+a*6.),cos(p.x*30.-a*6.)); if(length(pp-swim(k,ph))>.36*sz) continue; float near=9, bt=0, lt=0; const int N=22; float dt=.0042*sz; float2 pv=swim(k,ph), hd=normalize(pv-swim(k,ph-dt)); float2 a0=pv;
      for(int i=1;i<=N;i++){ float2 c1=swim(k,ph-dt*i); float2 dir=normalize(pv-c1+1e-6); float t=float(i)/N; float2 a1=c1+float2(-dir.y,dir.x)*.011*sz*sin(a*16.*(1+k%2)-t*6.)*t*t*3.; float2 e=a1-a0, v=pp-a0; float u=clamp(dot(v,e)/dot(e,e),0.,1.); float dd=length(v-e*u); if(dd<near){ near=dd; bt=(i-1+u)/N; lt=dd*sign(e.x*v.y-e.y*v.x); } pv=c1; a0=a1; }
      float R=sz*.030*sqrt(clamp(bt*5.,0.,1.))*(1-.74*smoothstep(.22,.80,bt))*smoothstep(.90,.80,bt); float best=near-R, side=lt/max(R,.001), al=abs(lt); if(dot(pp-swim(k,ph),hd)>0.&&bt<=0.) best=near;
      float sp=clamp((bt-.74)/.26,0.,1.), Rt=sz*(.007+.036*pow(sp,.8)); float fin=max(near-Rt,Rt*1.5*smoothstep(.45,1.,sp)-al-.004*sz); fin=bt<.74||bt>=.999?9.:fin; float pq=(bt-.24)/.15; if(pq>0&&pq<1) fin=min(fin,near-sz*(.024+.036*pow(sin(3.14159*pow(pq,.55)),.8)*(1-.35*pq)));
      float m=smoothstep(.0012,-.0012,best), mf=smoothstep(.0016,-.0016,fin)*(.78+.22*sin(side*9.)); if(pass==0){ c*=1-.42*smoothstep(.012,-.006,min(best,fin)); continue; }
      float pat=fbm(float2(bt*7.+k*9.,side*.9+k*3.),BIG,4); float3 base=k%3==2?float3(.95,.62,.16):float3(.96,.93,.88); float3 sp0=k%3==1?float3(.10,.10,.13):float3(.95,.26,.07); float3 f=mix(base,sp0,smoothstep(.47,.53,pat+(k%3==0?.06:0.))); f*=.72+.38*sqrt(max(1-side*side,0.)); float ey=length(float2((bt-.085)*sz*.40,al-R*.66)); f=mix(f,float3(.03),smoothstep(.0036*sz,.0026*sz,ey)); 
      c=mix(c,mix(base,sp0,.30)*.85+.05,mf*.66); c=mix(c,f,m); }
  for(int i=0;i<9;i++){ float2 r3=h2(float2(i,51.)); float2 o=float2(r3.x<.5?-.82+.42*r3.x*2.:.42+.44*(r3.x-.5)*2.,(r3.y-.5)*1.05)+.008*float2(sin(a+i),cos(a+i*2.)); float R=.055+.055*h1(float2(i,8.)); for(int e=0;e<2;e++){ float2 v=p-o-(e==0?float2(.012,-.02):float2(0)); float r=length(v), an=atan2(v.y,v.x)+i*1.7+.05*sin(a+i); an=an-TAU*floor(an/TAU+.5); float notch=smoothstep(.0,.05,abs(an)*r/R-.10*r/R-.0); float m=smoothstep(.0015,-.0015,r-R*(1+.02*sin(an*9.)))*notch; if(e==0) c*=1-.45*m; else { float vein=pow(abs(sin(an*7.)),18.)*.12; float3 g=mix(float3(.10,.30,.13),float3(.24,.50,.20),r/R+.25*(fbm(v*22.+i,BIG,4)-.5)); c=mix(c,g*(1+.22*smoothstep(.86,1.,r/R))+vein*float3(.3,.4,.2),m); } }
    if(i%3==0){ float2 v=p-o-float2(R*.25,R*.15); float r=length(v), an=atan2(v.y,v.x); for(int l=0;l<3;l++){ float R2=R*(.62-.17*l)*(.72+.28*abs(cos(an*4.+l*.8))); c=mix(c,mix(float3(1.,.93,.95),float3(.98,.50,.66),smoothstep(R2,0.,r))*(.86+.08*l),smoothstep(.0012,-.0012,r-R2)); } c=mix(c,float3(1.,.80,.25),smoothstep(.0012,-.0012,r-R*.13)); } }
  return c+rip*.03;
}

// 21 Lanterns over a lake
float3 lampSky(float2 p, float ph){ float a=TAU*ph; float3 c=mix(float3(.40,.17,.24),float3(.045,.045,.15),smoothstep(-.08,.34,p.y)); c=mix(c,float3(.012,.016,.065),smoothstep(.2,.6,p.y)); c+=stars(p,ph,.13)*smoothstep(.05,.35,p.y); for(int i=0;i<3;i++){ float y=-.10+.13*pow(fbm(float2(p.x*(1.2+.5*i)+i*8.,i*2.),BIG,7),1.3)*(1.4-.3*i)+.03*(2-i)-.02; c=mix(c,mix(float3(.17,.08,.17),float3(.022,.018,.055),i/2.),smoothstep(.001,-.001,p.y-y)); }
  for(int l=0;l<7;l++){ float z=l/6.; float sc=mix(9.,2.3,pow(z,.8)); float2 g=p*sc+float2(l*2.7+.22*sin(a+l*1.9+p.y*1.4),0); int K=int(round(mix(2.,3.,z))); g.y-=K*ph; float2 i=floor(g); float2 id=float2(i.x,md(i,float2(K)).y), rr=h2(id+l*17.); if(h1(id+l*3.+.5)<mix(.45,.55,z)) continue; float2 f=fract(g)-.5-(rr-.5)*.42; f=rot(f,.10*sin(a*(1+l%2)+rr.x*30.)); float2 q=f/mix(.125,.105,z); float wd=.78+.20*q.y; float body=max(abs(q.x)-wd*(1-.10*q.y*q.y),abs(q.y)-1.); float gl=exp(-dot(f,f)*mix(26.,32.,z)); float fl=.86+.14*sin(a*(5+int(rr.x*6.))+rr.y*40.); c+=float3(1.,.42,.13)*gl*.30*fl*mix(.5,1.,z); float e=mix(.18,.05,z); float m=smoothstep(e,-e,body); float3 pc=mix(float3(1.5,.86,.32),float3(.95,.26,.07),smoothstep(-1.1,1.2,q.y))*fl; pc*=.86+.14*smoothstep(.02,.09,abs(fract(q.x*1.5+.25)-.5)*(wd)); pc+=float3(.9,.7,.35)*exp(-dot(q-float2(0,-.75),q-float2(0,-.75))*3.); c=mix(c,pc*mix(.62,1.,z),m); }
  return c; }
float3 lanterns(float2 p, float ph){ float hz=-.17; if(p.y>hz) return lampSky(p,ph); float dep=hz-p.y, per=1./(dep+.03); float a=TAU*ph; float2 q=float2(p.x,2*hz-p.y); float r=sin(per*2.1+a*3.+p.x*6.)+.6*sin(per*4.7-a*5.+p.x*17.)+.4*sin(per*8.3+a*7.-p.x*29.); q.x+=r*.0045*(1+dep*3.); q.y+=r*.011*(.3+dep*2.5); return lampSky(q,ph)*mix(.72,.42,smoothstep(0.,.33,dep))+float3(.012,.012,.035); }

// 22 Night train: riding along a viaduct
float3 train(float2 p, float ph){ float a=TAU*ph; float3 c=mix(float3(.22,.30,.52),float3(.020,.035,.12),smoothstep(-.12,.50,p.y)); c+=stars(p,ph,.13)*smoothstep(.05,.3,p.y); float2 mo=p-float2(.46,.345); float r=length(mo); c+=float3(.45,.55,.75)*.42*exp(-r*5.); c=mix(c,float3(1.05,1.05,.98)*(.86+.2*fbm(mo*22.+5.,BIG,4)),smoothstep(.074,.072,r)); float cl=fbm(float2(p.x*2.+4.*ph,p.y*8.),float2(4,BIG.y),6); c=mix(c,float3(.30,.38,.58),smoothstep(.48,.75,cl)*.55*smoothstep(-.05,.15,p.y));
  for(int i=0;i<5;i++){ float z=i/4.; float per=float(4<<i)*1.; float sc=mix(1.5,3.0,z); float x=p.x*sc+per*ph+i*3.; float n=fbm(float2(x,i*4.+1.),float2(per,BIG.y),7); float y=mix(.10,-.27,z)+mix(.34,.12,z)*(n-.46); float3 lc=mix(float3(.17,.24,.42),float3(.016,.030,.060),pow(z,.7)); 
    if(i==0){ float snow=smoothstep(.045,.0,y-p.y+.05*(fbm(float2(x*9.,p.y*18.),float2(per*9.,BIG.y),4)-.5)); lc=mix(lc,float3(.62,.70,.88),snow*smoothstep(.10,.18,y)*.8); }
    if(i>1){ float n2=(i==2?16.:(i==3?11.:8.)); float tx=x*n2/sc*1.; tx=x*n2*.5; float id=md(float2(floor(tx)),float2(per*n2*.5)).x; float th=(.03+.035*z)*(1.+h1(float2(id,i)))*step(.25,h1(float2(id,i+7.))); float yy=(p.y-y+.01)/max(th,.001); if(yy>0&&yy<1&&abs(fract(tx)-.5)<.45*(1-yy)*(.7+.3*fract(-yy*5.))){ c=lc; continue; } }
    float mist=exp(-max(y-p.y,0.)*mix(7.,16.,z)); c=mix(c,lc,smoothstep(.0008,-.0008,p.y-y)); if(p.y<y) c=mix(c,float3(.22,.30,.48),(1-mist)*.42*(1-z)); 
    if(i==3){ float hx=x*3.; float id=md(float2(floor(hx)),float2(per*3.)).x; if(h1(float2(id,40.))>.80){ float2 q=float2(fract(hx)-.5,(p.y-y+.018)*3./1.0*3.); c+=float3(1.,.62,.25)*(smoothstep(.05,.03,max(abs(q.x),abs(q.y)))*1.2+.25*exp(-dot(q,q)*30.)); } } }
  c+=float3(.13,.19,.34)*.75*smoothstep(-.16,-.46,p.y)*(.55+.45*fbm(float2(p.x*3.+16.*ph,p.y*9.),float2(16,BIG.y),5));
  float by=-.215, bh=.040; float x=p.x+16.*ph*.4*1.; float ar=.4; float X=(p.x*1.+6.4*ph)/ar; float fx=(fract(X)-.5)*ar; float dy=p.y-by; if(dy<0){ float arch=length(float2(fx,max(dy+.165,0.)))-.158; if(dy+.165<0) arch=abs(fx)-.158; if(arch>0||dy>-bh*.0-.012){ float bx=X*8.; float br=fbm(float2(X*24.,p.y*60.),float2(16.*24.,BIG.y),3); float line=smoothstep(.06,.0,abs(fract(p.y*42.)-.5)-.42)*.0; c=mix(float3(.055,.065,.11),float3(.10,.115,.18),br)*(1-.5*smoothstep(.0,.35,-dy)); c+=float3(.18,.24,.36)*.5*smoothstep(.010,.0,arch)*step(dy,-.012); } }
  float2 t=p-float2(0,by+.004*0.+.0010*sin(a*37.)); float inside=0; 
  if(t.y>0&&t.y<.16){ float X2=t.x+.02; float cl2=.62; float k=floor(X2/cl2+.5); float2 q=float2(X2-k*cl2,t.y-.078); float body=rbox(q,float2(.298,.052),.016); float roof=rbox(q-float2(0,.052),float2(.285,.010),.008); float bog=min(rbox(float2(abs(q.x)-.20,q.y+.058),float2(.052,.012),.004),rbox(q+float2(0,.052),float2(.31,.006),.002)); float whe=length(float2(abs(abs(q.x)-.20)-.028,q.y+.064))-.0135; float m=smoothstep(.0008,-.0008,min(body,min(roof,min(bog,whe)))); float3 tc=mix(float3(.10,.030,.045),float3(.34,.070,.075),smoothstep(-.06,.06,q.y)); tc=mix(tc,float3(.80,.62,.30),smoothstep(.0014,.0004,abs(q.y+.020)-.0012)); if(body>0) tc=float3(.045,.045,.065); if(roof<0) tc=float3(.13,.14,.20)+.10*smoothstep(-.004,.006,q.y-.052); 
    float wx=q.x*15.5; float wi=floor(wx+.5); if(abs(wi)<=4){ float2 wq=float2((wx-wi)/15.5,q.y-.012); float wd=rbox(wq,float2(.0215,.0195),.004); float lit=h1(float2(wi+k*20.,3.))>.12?1.:.15; float3 wc=mix(float3(1.25,.72,.32),float3(1.35,.98,.58),smoothstep(-.02,.02,wq.y))*lit; float who=h1(float2(wi,k+60.)); if(who>.45){ float2 hq=wq-float2((who-.72)*.03,-.006+.0008*sin(a*9.+wi)); float hd=min(length(hq)-.0062,rbox(hq+float2(0,.016),float2(.0105,.010),.007)); wc=mix(wc,float3(.16,.06,.05),smoothstep(.0008,-.0008,hd)); } wc*=1-.5*step(abs(wq.y-.012),.0009); tc=mix(tc,wc,smoothstep(.0008,-.0008,wd)); tc+=float3(1.,.55,.22)*.10*exp(-max(wd,0.)*110.)*lit; } c=mix(c,tc,m); }
  c+=float3(1.,.55,.22)*.10*exp(-abs(t.y-.02)*16.)*(.8+.2*sin(p.x*40.)); if(t.y<0&&t.y>-.012) c+=float3(.9,.5,.2)*.10;
  float K=8.; float px=(p.x+12.8*ph*1.)/1.6; float pf=(fract(px)-.5)*1.6; float pole=smoothstep(.0042,.0030,abs(pf))*step(p.y,.12)*step(by,p.y); float armr=smoothstep(.0026,.0016,abs(p.y-.105))*step(abs(pf-.03),.05); c=mix(c,float3(.012,.018,.04),max(pole,armr)); float wy=.098-.030*(1-pow(pf/.8,2.)); c=mix(c,float3(.015,.02,.05),smoothstep(.0014,.0006,abs(p.y-wy))*.8);
  return c; }

// 23 Little island with a lighthouse
float2 isle(float3 p, float ph){ float a=TAU*ph; if(p.y>2.1) return float2(p.y-1.9,0); float r=length(p.xz); float hgt=r>2.1?-.17:.42*smoothstep(1.75,.25,r+.28*(fbm(p.xz*1.3+7.,BIG,4)-.5)*2.)+.10*(fbm(p.xz*2.4+3.,BIG,4)-.5)-.12; float2 h=float2((p.y-hgt)*.55,1); 
  float w=-.03+.018*sin(p.x*3.+a*4.)+.014*sin(p.z*4.-a*5.+p.x)+.010*sin(p.x*7.-p.z*5.+a*7.); h=un(h,float2((p.y-w)*.8,2));
  float3 q=p-float3(-.42,.26,-.28); h=un(h,float2(cy(q-float3(0,.62,0),.185-.075*(q.y-.0)/1.2,.62,.01)*.9,3)); h=un(h,float2(cy(q-float3(0,1.26,0),.19,.022,.005),4)); h=un(h,float2(cy(q-float3(0,1.37,0),.085,.10,.01),5)); h=un(h,float2(max(length(float3(q.x,(q.y-1.47)*.9,q.z))-.135,1.47-q.y),6));
  float3 b=p-float3(.36,.34,.10); b.xz=rot(b.xz,.5); h=un(h,float2(rb(b,float3(.23,.13,.16),.01),7)); float rf=max(dot(float2(abs(b.z),b.y-.11),normalize(float2(1.,1.15)))-.135,abs(b.x)-.27); rf=max(rf,.115-b.y); h=un(h,float2(rf*.9,6)); h=un(h,float2(rb(b-float3(.12,.30,-.05),float3(.032,.09,.032),.005),8));
  for(int i=0;i<9;i++){ float2 o=h2(float2(i,71.))-.5; float an=i*.698+.3; float2 c=float2(cos(an),sin(an))*(.80+.32*o.x); if(i==0||i==1) continue; if(i==5) c*=.72; float s=.72+.5*(o.y+.5); float gy=.42*smoothstep(1.75,.25,length(c))-.10; float3 t=p-float3(c.x,gy,c.y); float far=length(t-float3(0,.28*s,0))-.42*s; if(far>.25){ h=un(h,float2(far,0)); continue; } t.xy=rot(t.xy,.03*sin(a*2.+i)); h=un(h,float2(cy(t-float3(0,.06*s,0),.025*s,.09*s,.005),9)); for(int k=0;k<3;k++){ float y=t.y-(.15+.13*k)*s; float R=(.17-.042*k)*s; float cone=max(dot(float2(length(t.xz),y),normalize(float2(1.,.75)))-R*.80,-y); h=un(h,float2(cone*.85,10)); } }
  float ba=a; float3 bo=p-float3(1.95*cos(ba),.02+.02*sin(a*6.),1.45*sin(ba)); bo.xz=rot(bo.xz,-atan2(1.45*cos(ba),-1.95*sin(ba))); bo.xy=rot(bo.xy,.05*sin(a*6.+1.)); float hull=max(el(bo-float3(0,.05,0),float3(.24,.12,.085)),bo.y-.055); h=un(h,float2(hull*.8,6)); h=un(h,float2(cy(bo-float3(0,.22,0),.008,.18,.0),9)); float sail=max(max(abs(bo.z)-.006,-(bo.x+.0)-.0+.0),dot(float2(bo.x-.02,bo.y-.10),normalize(float2(1.6,1.)))-.155); sail=max(sail,.09-bo.y); sail=max(sail,.012-bo.x); h=un(h,float2(sail*.8,3)); return h; }
float3 island(float2 p, float ph){ float a=TAU*ph; float ya=.32*sin(a); float3 ro=float3(5.6*sin(ya),2.05,5.6*cos(ya)), ta=float3(0,.42,0), w=normalize(ta-ro), u=normalize(cross(w,float3(0,1,0))), v=cross(u,w), d=normalize(p.x*u+p.y*v+1.75*w);
  float3 L=normalize(float3(-.75,.42,.35)), Lc=float3(1.35,.72,.46); float3 sky=mix(float3(1.,.60,.48),float3(.36,.36,.66),smoothstep(-.22,.30,d.y+.10)); sky=mix(sky,float3(.13,.16,.40),smoothstep(.12,.55,d.y)); sky+=stars(p,ph,.08)*smoothstep(.22,.5,p.y)*.8; float cl=fbm(float2(p.x*1.8+4.*ph,p.y*6.+2.),float2(4,BIG.y),6); sky=mix(sky,float3(1.08,.66,.60),smoothstep(.48,.72,cl)*.55*smoothstep(-.05,.2,p.y));
  float t=3., m=0; for(int i=0;i<110;i++){ float2 h=isle(ro+d*t,ph); if(h.x<.0010*t){ m=h.y; break; } t+=h.x*.85; if(t>30.) break; } float3 c=sky;
  if(m>0){ float3 x=ro+d*t; float2 e=float2(.0016,-.0016); float3 n=normalize(e.xyy*isle(x+e.xyy,ph).x+e.yyx*isle(x+e.yyx,ph).x+e.yxy*isle(x+e.yxy,ph).x+e.xxx*isle(x+e.xxx,ph).x); float3 al=.5, em=0; int k=int(m+.1);
    if(k==1){ float g=fbm(x.xz*7.,BIG,4); al=mix(float3(.93,.76,.52),mix(float3(.22,.44,.20),float3(.40,.58,.26),g),smoothstep(.07,.13,x.y+.05*(g-.5))); if(n.y<.72) al=mix(al,float3(.48,.40,.38),smoothstep(.74,.60,n.y)); } if(k==3){ al=float3(.95,.92,.88); float y=x.y-.26; if(length(x.xz-float2(-.42,-.28))<.3&&fract(y*2.42)>.5) al=float3(.86,.22,.18); } if(k==4) al=float3(.20,.20,.26); if(k==5) em=float3(1.5,1.1,.55); if(k==6) al=float3(.84,.25,.20); if(k==7){ al=float3(.95,.88,.76); float3 b=x-float3(.36,.34,.10); b.xz=rot(b.xz,.5); if(b.z>.14){ float2 wq=float2(abs(b.x)-.12,b.y-.01); if(max(abs(wq.x),abs(wq.y))<.042) em=float3(1.3,.78,.32); if(rbox(b.xy+float2(0,.045),float2(.035,.075),.01)<0) al=float3(.42,.24,.16); } } if(k==8) al=float3(.60,.35,.30); if(k==9) al=float3(.36,.24,.17); if(k==10) al=mix(float3(.10,.30,.22),float3(.22,.46,.28),h1(floor(x.xz*2.)));
    float sh=1, tt=.03; for(int i=0;i<26;i++){ float h=isle(x+n*.006+L*tt,ph).x; sh=min(sh,.5+.5*h/(.06*tt+.004)); if(sh<0||tt>5.) break; tt+=clamp(h,.03,.35); } sh=max(sh,0.); sh=sh*sh*(3-2*sh); float ao=0, sc=1; for(int i=1;i<4;i++){ float h=.08*i; ao+=(h-isle(x+n*h,ph).x)*sc; sc*=.7; } ao=clamp(1-1.2*ao,0.,1.);
    float3 amb=mix(float3(.24,.16,.18),float3(.42,.40,.62),.5+.5*n.y); c=al*(Lc*max(dot(n,L),0.)*sh+amb*ao*1.1)+em;
    if(k==2){ float r=length(x.xz); float dep=smoothstep(1.35,2.7,r+.25*(fbm(x.xz*1.3+7.,BIG,4)-.5)); float3 rf=reflect(d,n); rf.y=abs(rf.y); float3 rs=mix(float3(1.,.60,.48),float3(.30,.32,.62),smoothstep(-.02,.45,rf.y)); float F=.05+.75*pow(1-max(dot(n,-d),0.),3.); c=mix(float3(.16,.62,.60),float3(.04,.20,.36),dep)*(.45+.55*sh)*.95+rs*F; float fo=sin((r+.28*(fbm(x.xz*1.3+7.,BIG,4)-.5)*1.4)*16.-a*4.); c=mix(c,float3(1.,.94,.90),smoothstep(.72,.95,fo)*smoothstep(1.95,1.45,r)*smoothstep(1.15,1.4,r)*.75); c+=Lc*pow(max(dot(normalize(L-d),n),0.),160.)*sh*.9; }
    c=mix(c,sky,1-exp(-max(t-7.,0.)*.11)); }
  float3 lp=float3(-.42,1.63,-.28); float2 sp=float2(dot(lp-ro,u),dot(lp-ro,v))/dot(lp-ro,w)*1.75; for(int s=0;s<2;s++){ float an=a*2.+s*3.14159; float3 bd=float3(cos(an),0,sin(an)); float3 w0=lp-ro; float b=dot(d,bd), dd=dot(d,w0), ee=dot(bd,w0), den=1-b*b; float tb=(b*dd-ee)/max(den,1e-3); tb=clamp(tb,0.,4.5); float tc=dot(lp+bd*tb-ro,d); float ds=length(ro+d*tc-lp-bd*tb); if(tc<t) c+=float3(1.,.82,.50)*.34*exp(-pow(ds/(.035+.075*tb),2.))*exp(-tb*.55); } c+=float3(1.,.75,.40)*(.30*exp(-length(p-sp)*13.)); return c; }

// 24 Jellyfish
float3 jelly(float2 p, float ph){ float a=TAU*ph; float3 c=mix(float3(.012,.040,.13),float3(.020,.16,.32),smoothstep(-.5,.55,p.y+.12*sin(p.x*2.))); float ray=vn(float2((p.x+p.y*.45)*7.+.5*sin(a),4.*ph),float2(BIG.x,4))*vn(float2((p.x+p.y*.45)*15.,4.*ph+2.),float2(BIG.x,4)); c+=float3(.10,.36,.50)*ray*smoothstep(-.35,.6,p.y)*.9;
  for(int l=0;l<4;l++){ float sc=5.+4.*l; int K=2+l; float2 g=p*sc; g.y-=K*ph; g.x+=.3*sin(a+l+p.y*3.); float2 i=floor(g), f=fract(g)-.5; float2 id=float2(i.x,md(i,float2(K)).y), r=h2(id+l*7.); float d=length(f-(r-.5)*.6); c+=float3(.40,.80,1.)*exp(-d*d/(.0006+.0016*r.x))*.32*step(.4,h1(id+l*2.)); }
  for(int k=0;k<8;k++){ float z=(k+.5)/8.; float2 r=h2(float2(k,41.)); float S=mix(.055,.165,z*z*.6+.4*z); int n=5+k%3; float bt=a*n+r.x*TAU; float pul=sin(bt); float2 o=float2((fract(r.x*3.7+k*.377)-.5)*1.55,(r.y-.5)*.62+.10)+float2(.05*sin(a+k*2.),.045*sin(a+k)+.012*sin(bt-1.2)); float2 q=rot(p-o,.16*sin(a+k*1.3)); q/=S; if(abs(q.x)>1.8||q.y>1.4||q.y<-4.6) continue; float3 hue=k%3==0?float3(1.,.42,.62):(k%3==1?float3(.42,.68,1.):float3(.72,.46,1.)); float fade=mix(.40,1.,z); float W=1+.13*pul, H=.86-.10*pul;
    float bell=length(float2(q.x/W,(q.y)/(q.y>0?H:.32)))-1.; float rimw=.07*sin(atan2(q.y,q.x)*18.)*smoothstep(.2,-.3,q.y); bell+=rimw*.5; float e=.03+.10*(1-z); float m=smoothstep(e,-e,bell); 
    float ten=0; if(q.y<.05) for(int j=0;j<9;j++){ float u=(j-4)/4.; float y=-q.y; float len=2.4+1.5*h1(float2(j,k)); float x=u*W*(.88-.10*y*.3)+.10*y*sin(y*2.1-bt*1.+j*.9)*.8+.05*y*sin(y*4.3-a*3.+j*2.); float wd=.020*(1-y/len)+.006; ten+=exp(-pow((q.x-x)/wd/1.3,2.))*step(y,len)*smoothstep(len,len*.4,y)*.55; } 
    float arm=0; if(q.y<.1) for(int j=0;j<4;j++){ float u=(j-1.5)/3.; float y=-q.y; float x=u*.62+.13*y*sin(y*2.6-bt+j*1.7); float wd=.085*(1-y/2.6)*(1+.4*sin(y*15.+j*3.-bt)); arm+=exp(-pow((q.x-x)/max(wd,.01),2.))*step(y,2.6)*smoothstep(2.6,.8,y)*.42; }
    c+=hue*(ten*.42+arm*.55)*fade*(1-m*.6); float ed=smoothstep(-.42,.0,bell); float org=0; for(int j=0;j<4;j++){ float2 oq=q-float2((j-1.5)*.30*W,.30-.06*abs(j-1.5)); org+=smoothstep(.05,.0,abs(length(oq*float2(1.,1.3))-.115)-.02); } float rib=pow(abs(cos(q.x/W*8.)),10.)*.20*smoothstep(-.2,.5,q.y); float3 bc=hue*(.20+.62*ed+.45*org+rib)+float3(.8,.9,1.)*.32*smoothstep(.5,.0,length(q-float2(-.36,.42))); c=mix(c,c*.45+bc*fade,m*.88); c+=hue*.14*exp(-max(length(q-float2(0,.1))-1.,0.)*2.4)*fade*(1-m)*(.8+.2*pul)*smoothstep(1.8,1.1,abs(q.x))*smoothstep(1.4,1.1,q.y); }
  return c; }

// 25 Pixel city
float3 pixels(float2 p, float ph){ float a=TAU*ph; float N=200.; p=(floor(p*N)+.5)/N; float ti=floor(ph*240.)/240.; float3 c; float y=p.y+.02*(fract((floor(p.x*N)+floor(p.y*N))*.5)*2.-.5); float3 S[6]={float3(1.,.62,.40),float3(.96,.38,.42),float3(.66,.24,.50),float3(.36,.17,.48),float3(.17,.12,.38),float3(.07,.07,.24)}; c=S[clamp(int((y+.14)*9.),0,5)];
  float2 s=p-float2(-.28,.115); float r=length(s); c=mix(c,float3(1.,.88,.58),step(r,.115)); if(r<.115&&fract(p.y*20.)<.22&&p.y<.10) c=S[1]; if(p.y>.16){ float2 g=floor(p*N/3.); if(h1(g)>.993) c+=.55*(.5+.5*sin(a*8.+h1(g+3.)*40.)>.4?1.:.3); }
  for(int k=0;k<4;k++){ float cx=md(float2(p.x+.8*ph+k*.43),float2(.8*1.)).x-.4; if(k%2) continue; float cyy=.235+.05*k; float cw=0; for(int j=0;j<4;j++) cw=max(cw,step(abs(cx-(j-1.5)*.035),.030)*step(abs(p.y-cyy-.008*(j%3)),.010+.004*(j%2))); c=mix(c,float3(.98,.62,.58),cw*.75); }
  for(int l=0;l<4;l++){ float z=l/3.; float bw=mix(.036,.105,z); int K=l==0?8:(l==1?10:(l==2?12:16)); int R=K*3; float X=p.x/bw+K*ti+l*7.; float i=floor(X); float id=md(float2(i),float2(K)).x+0.; float fx=(X-i); float hh=mix(.10,-.20,z)+mix(.20,.24,z)*h1(float2(id,l*5.+2.)); hh=floor(hh*N)/N; float2 pr=h2(float2(id,l*9.)); float top=hh+(pr.x>.6&&abs(fx-.5)<.22?.022*(1+z):0.)+(pr.y>.7&&abs(fx-.5)<.5*3./(bw*N)*.35?.05*(1+z*.5):0.); float gap=step(.03,fx); 
    if(p.y<top&&(p.y<hh-.03*0.||true)&&gap>0){ float3 b=mix(float3(.50,.22,.46),float3(.045,.040,.12),pow(z,.6)); if(fx<.10) b*=1.35; if(p.y>hh-1.5/N&&p.y<hh) b*=1.5; float px=max(2.,round(bw*N/(l<2?4.:7.))); float2 w=floor(float2(fx*bw*N,(hh-p.y)*N)/float2(px,px*1.25)); float2 wf=fract(float2(fx*bw*N,(hh-p.y)*N)/float2(px,px*1.25)); float nx=floor(bw*N/px); if(p.y<hh-.012&&w.x>=0&&w.x<nx&&fx>.12&&fx<.93&&wf.x>.34&&wf.y>.42){ float q=h1(w+float2(id*17.,l*31.)); float on=step(.50,q); if(q>.90) on=step(.5,fract(ti*4.+q*37.)); float3 wc=q>.80?float3(.45,.85,1.):(q>.62?float3(1.,.80,.42):float3(1.,.62,.32)); b=mix(b*.8,wc*mix(.62,1.,z),on); }
      if(l==3&&pr.x<.42){ float2 sq=float2((fx-.5)*bw,p.y-(hh-.075)); if(abs(sq.x)<.030&&abs(sq.y)<.014){ float on=fract(ti*8.+id*.3)<.88?1.:.25; b=(max(abs(sq.x)-.025,abs(sq.y)-.009)>0?1.:(h1(floor(sq*N/2.)+id)>.45?.9:.12))*mix(float3(1.,.25,.60),float3(.20,.90,.95),step(.5,pr.y))*on; } }
      if(pr.y>.7&&p.y>top-.008&&fract(ti*10.+id*.37)<.5) b=float3(1.,.22,.22); c=b; } }
  for(int k=0;k<7;k++){ float2 q=h2(float2(k,81.)); float dir=k%2?1.:-1.; float cx=fract(q.x+dir*ti*(1+k%3))*2.4-1.2; float yy=floor((-.02+.22*q.y)*N)/N; float2 v=float2((p.x-cx)*dir,p.y-yy); if(abs(v.x)<.017&&v.y>=0&&v.y<.0155){ c=float3(.10,.09,.20); if(v.y>.006&&abs(v.x)<.008) c=float3(.45,.85,1.); if(v.x>.0118) c=float3(1.,.95,.7); if(v.x<-.0118) c=float3(1.,.2,.3); } if(v.x<-.017&&v.x>-.09&&abs(v.y-.007)<.0026) c+=float3(1.,.20,.35)*(.45*(1+(v.x+.017)/.073)); }
  if(p.y<-.37){ float rx=p.x*1.+0.; c=float3(.055,.045,.11); if(p.y>-.376) c=float3(.30,.22,.42); float d=fract(p.x*5.+20.*ti*1.); if(abs(p.y+.44)<.0045&&d<.5) c=float3(.95,.72,.35); for(int k=0;k<6;k++){ float2 q=h2(float2(k,91.)); float dir=k%2?1.:-1.; float cx=fract(q.x+dir*ti*(2+k%2))*2.5-1.25; float yy=k%2?-.485:-.425; float2 v=float2((p.x-cx)*dir,p.y-yy); float3 cc=k%3==0?float3(.95,.35,.28):(k%3==1?float3(.25,.70,.80):float3(.95,.80,.45)); if(abs(v.x)<.045&&v.y>.004&&v.y<.021) c=cc; if(abs(v.x+.004)<.024&&v.y>=.021&&v.y<.036) c=abs(abs(v.x+.004)-.012)<.0085?float3(.55,.85,1.):cc*.8; if(length(float2(abs(v.x)-.027,v.y-.004))<.0085) c=float3(.03); if(v.x>.045&&v.x<.12&&abs(v.y-.012)<.003+.10*(v.x-.045)) c+=float3(.9,.75,.4)*.4*(1-(v.x-.045)/.075); } }
  return c; }

// 26 Neural net: signals running through layers of nodes (AI set)
float3 net(float2 p, float ph){ float a=TAU*ph; float3 c=mix(float3(.020,.014,.045),float3(.006,.010,.030),smoothstep(-.5,.5,p.y)); float n=fbm3(float3(p*1.5+5.,2.*ph),float3(BIG,2),5); c+=float3(.16,.07,.26)*smoothstep(.4,.85,n)*.5;
  const int L=6, M=7; float2 q[L*M]; float z[L*M]; float ya=.42*sin(a), pa=.10*sin(a+1.);
  for(int l=0;l<L;l++) for(int m=0;m<M;m++){ int k=l*M+m; float2 r=h2(float2(l,m)); float3 v=float3((l-2.5)*.50,(m-3.)*.27+.05*sin(a*(1+k%2)+r.x*6.),.55*(r.y-.5)*2.+.04*sin(a+k)); v.xz=float2(v.x*cos(ya)-v.z*sin(ya),v.x*sin(ya)+v.z*cos(ya)); v.yz=float2(v.y*cos(pa)-v.z*sin(pa),v.y*sin(pa)+v.z*cos(pa)); float w=1.9/(2.2-v.z); q[k]=v.xy*w*.92; z[k]=w; }
  for(int l=0;l<L-1;l++) for(int m=0;m<M;m++) for(int j=0;j<3;j++){ int k=l*M+m, o=(l+1)*M+(m+j*2+int(h1(float2(m,l))*3.))%M; float2 A=q[k], B=q[o], e=B-A, v=p-A; float u=clamp(dot(v,e)/dot(e,e),0.,1.); float d=length(v-e*u); if(d>.06) continue; float w=mix(z[k],z[o],u); float3 h=mix(float3(1.,.48,.30),float3(.30,.62,1.),(l+u)/5.); c+=h*.20*w*smoothstep(.0020*w,.0002,d); float r=h1(float2(k,o)); float s=fract(ph*(2+int(r*3.))+r*9.-(l+u)*.2); float tr=smoothstep(.70,.95,s)*smoothstep(1.,.95,s)*step(.30,h1(float2(o,k))); c+=h*tr*w*(1.6*exp(-d*d/(6e-6*w*w))+.35*exp(-d*70.)); }
  for(int k=0;k<L*M;k++){ float d=length(p-q[k]); if(d>.22) continue; float w=z[k]; int l=k/M; float r=h1(float2(k,3.)); float3 h=mix(float3(1.,.48,.30),float3(.30,.62,1.),l/5.); float on=pow(.5+.5*sin(a*(3+int(r*4.))+r*40.),6.); float R=.0125*w; c+=h*(.10+.5*on)*exp(-d*(24.-6.*on)/w); float m=smoothstep(R,R-.0016,d); c=mix(c,h*(.30+1.1*on)+.9*smoothstep(R*.75,0.,length(p-q[k]-float2(-.3,.35)*R))*(.35+on),m); }
  return c; }

// 27 Conversation: messages drifting by (ChatGPT set)
float3 chat(float2 p, float ph){ float a=TAU*ph; float3 c=mix(float3(.72,.86,.95),float3(.40,.60,.90),smoothstep(-.6,.6,p.y-.35*p.x)); c=mix(c,float3(.93,.90,.99),.55*smoothstep(.35,.8,fbm3(float3(p*1.1+2.,2.*ph),float3(BIG,2),4)));
  for(int l=0;l<3;l++){ float z=l/2.; float sc=mix(1.9,.92,z); float2 q=p*sc; float t=-.10; q=float2(q.x*cos(t)-q.y*sin(t),q.x*sin(t)+q.y*cos(t)); q.x+=l==0?.35:(l==1?-.42:0.); const float H=.235; int K=l==0?4:(l==1?6:8); float Y=q.y/H-K*ph+40.; float j=floor(Y); float blur=mix(.030,.0014,z*z);
    for(int o=1;o>=-1;o--){ float jj=j+o; float id=md(float2(jj),float2(K)).x+l*20.; float2 r=h2(float2(id,5.)); bool me=int(id)%2==0; bool dots=int(id)%4==3; int lines=dots?1:1+int(r.x*2.6); float hw=dots?.075:.13+.12*r.y; float hh=.034+.0205*(lines-1); float cx=(me?1.:-1.)*(.36-hw)+.012*sin(a+id); float2 v=float2(q.x-cx,(Y-jj-.5)*H-.008*sin(a+id*2.)); if(abs(v.x)>hw+.12||abs(v.y)>.16) continue;
      float d=rbox(v,float2(hw,hh),.034); float2 tl=v-float2((me?1.:-1.)*(hw-.018),-hh+.012); d=min(d,rbox(tl,float2(.024,.012),.012)); float sh=rbox(v+float2(-.006,.022),float2(hw,hh),.034); c=mix(c,c*float3(.62,.70,.86),.55*smoothstep(.045,-.03,sh)*mix(.4,1.,z)); float3 b=me?mix(float3(.16,.44,.96),float3(.36,.66,1.),smoothstep(-hh,hh,v.y)):mix(float3(.93,.95,1.),float3(1.),smoothstep(-hh,hh,v.y)); 
      if(dots){ for(int i=0;i<3;i++){ float hop=pow(max(sin(a*16.-i*.9),0.),2.); float dd=length(v-float2((i-1)*.030,.010*hop-.003)); b=mix(b,mix(float3(.62,.68,.80),float3(.25,.48,.92),hop),smoothstep(blur,-blur,dd-.0088)); } }
      else for(int i=0;i<lines;i++){ float w2=(hw-.034)*(i==lines-1?.35+.5*h1(float2(id,i+3.)):1.); float2 lv=v-float2(-(hw-.034)+w2,(lines-1)*.0205-i*.041); float ld=rbox(lv,float2(w2,.0078),.0078); b=mix(b,me?float3(.80,.90,1.):float3(.74,.79,.88),smoothstep(blur,-blur,ld)); }
      c=mix(c,mix(c*.35+b*.65,b,z),smoothstep(blur,-blur,d)); } }
  return pow(max(c,0.),1.5)*1.02; }

// 28 Ribbons: twisting bands of light (Gemini set)
float3 ribbons(float2 p, float ph){ float a=TAU*ph; float3 c=mix(float3(.012,.016,.050),float3(.030,.020,.075),smoothstep(-.5,.5,p.y+.3*p.x)); c+=stars(p,ph,.08)*.7; const float3 K[4]={float3(.18,.42,1.),float3(.52,.36,.98),float3(.95,.36,.52),float3(1.,.70,.28)};
  for(int i=0;i<9;i++){ float f=i/8.; float t=.18*sin(a+i*.4); float2 q=float2(p.x*cos(t)-p.y*sin(t),p.x*sin(t)+p.y*cos(t)); float x=q.x; float k=1.6+.25*i; float y=.20*sin(x*k*1.3+a+f*5.)+.12*sin(x*3.1-a*2.+f*9.)+(f-.5)*.36; float dy=.26*k*cos(x*k*1.3+a+f*5.)+.372*cos(x*3.1-a*2.+f*9.); float nd=(q.y-y)/sqrt(1+dy*dy); float tw=cos(x*2.4+a*(1+i%2)+f*7.); float w=.010+.088*abs(tw)*(.7+.3*sin(a+f*6.)); float u=nd/w; float e=.0016/w; float m=smoothstep(1.,1.-max(e*2.,.02),abs(u)); float hue=clamp((x*.55+.5)*3.+.5*sin(a+f*4.),0.,2.999); int h=int(hue); float3 b=mix(K[h],K[h+1],smoothstep(0.,1.,fract(hue))); float fold=u*sign(tw); float3 r=b*(.20+.55*smoothstep(-1.,1.,fold))+float3(1.)*.30*pow(max(1-abs(fold-.45),0.),7.)*abs(tw); r+=b*.10*pow(.5+.5*sin(u*24.),4.); r+=b*.75*smoothstep(.86,1.,abs(u)); c=mix(c,c*.35+r,m*.80); c+=b*.075*exp(-max(abs(nd)-w,0.)*22.); }
  return c; }

// 29 Paper garden: cut-paper hills, flowers and a small helper (Claude set)
float3 garden(float2 p, float ph){ float a=TAU*ph; float pap=.94+.12*(fbm(p*46.,BIG,3)-.0)*.5+.05*fbm(p*float2(7.,60.),BIG,3); float3 c=mix(float3(.98,.80,.58),float3(.92,.56,.40),smoothstep(-.1,.55,p.y)); 
  for(int i=3;i>=0;i--){ float R=.155+.085*i+.006*sin(a*2.-i*.8); float d=length(p-float2(.30,.13))-R; c*=1-.20*exp(-max(d,0.)*46.)*step(0.,d); c=mix(c,mix(float3(1.,.93,.78),float3(.96,.68,.46),i/3.5),smoothstep(.001,-.001,d)); }
  for(int k=0;k<3;k++){ float cx=md(float2(p.x+.1*k+(k+1)*0.+2.4*ph+k*.83),float2(2.4)).x-1.2; float cy0=.36-.09*k+.006*sin(a+k); float2 v=float2(cx,p.y-cy0); float d=min(rbox(v,float2(.12,.020),.02),min(length(v-float2(-.03,.02))-.040,length(v-float2(.035,.014))-.030)); float sd=min(rbox(v+float2(-.006,.014),float2(.12,.020),.02),length(v+float2(-.036+.066,.014-.02))-.040); c*=1-.22*smoothstep(.018,-.01,sd); c=mix(c,float3(1.,.95,.87),smoothstep(.0012,-.0012,d)); }
  const float3 H[5]={float3(.90,.60,.44),float3(.82,.44,.31),float3(.55,.55,.40),float3(.36,.44,.34),float3(.20,.28,.25)};
  for(int l=0;l<5;l++){ float z=l/4.; float x=p.x*(1.3+.2*l)+l*3.1+.03*sin(a+l); float y=.055-.125*l+.085*sin(x*1.7+l*1.3)+.04*sin(x*3.9+l*2.); float d=p.y-y; 
    if(l==3){ float2 hp=p-float2(-.34+.02*sin(a),.0); hp.y-=-.235+.020*abs(sin(a*4.)); float sq=1+.05*cos(a*8.); hp*=float2(sq,1/sq); float hr=length(hp*float2(1.,1.10))-.098; c*=1-.25*exp(-max(hr,0.)*30.)*step(0.,hr); if(hr<.01){ float3 hc=float3(.87,.45,.31)*(.80+1.7*(hp.y-hp.x*.4)); float bl=max(smoothstep(0.,.10,abs(fract(ph*4.+.3)-.5)*4.),.12); float lk=.012*sin(a+.5); for(int s2=-1;s2<=1;s2+=2){ float2 e=(hp-float2(s2*.034+lk,.022))/float2(1.,bl); hc=mix(hc,float3(.10,.04,.04),smoothstep(.0128,.0112,length(e))); hc=mix(hc,float3(1),smoothstep(.0044,.0034,length(hp-float2(s2*.034+lk-.004,.027)))*step(.9,bl)); hc=mix(hc,float3(.98,.58,.44),.6*smoothstep(.016,.008,length((hp-float2(s2*.058+lk,-.006))*float2(1.,1.4)))); } float sm=abs(length(hp-float2(lk,.010))-.017)-.0022; if(hp.y<.002) hc=mix(hc,float3(.25,.08,.07),smoothstep(.001,-.001,sm)); c=mix(c,hc,smoothstep(.0012,-.0012,hr)); } }
    if(l>0) for(int i=0;i<(l==4?9:11);i++){ float2 r=h2(float2(i,l*7.)); float fx=(i+.5+.6*(r.x-.5))/(l==4?9.:11.)*2.-1.; float X=fx*(1.3+.2*l)+l*3.1+.03*sin(a+l); float gy=.055-.125*l+.085*sin(X*1.7+l*1.3)+.04*sin(X*3.9+l*2.); float hgt=(.07+.10*r.y)*(.6+.8*z); float sway=.16*sin(a*(1+i%2)+fx*4.+l)+.05*sin(a*3.+i); float2 v=p-float2(fx,gy-.01); if(abs(v.x)>.16||v.y<-.03||v.y>hgt+.10) continue; float yy=clamp(v.y/hgt,0.,1.); float sx=sway*hgt*yy*yy; float st=max(abs(v.x-sx)-.0026*(1+z),max(v.y-hgt,-v.y)); float3 gc=mix(float3(.45,.52,.36),float3(.16,.26,.22),z); c=mix(c,gc,smoothstep(.001,-.001,st)); 
        for(int s2=-1;s2<=1;s2+=2){ float2 lv=v-float2(sx*.4,hgt*(.38+.10*s2)); lv=float2(lv.x*cos(.6*s2)+lv.y*sin(.6*s2),-lv.x*sin(.6*s2)+lv.y*cos(.6*s2)); lv.x-=s2*.028*(.7+z); float ld=length(lv/float2(.028,.009)/(.7+z))-1; c=mix(c,gc*(lv.y>0?1.18:.95),smoothstep(.06,-.06,ld)); }
        float2 f=v-float2(sway*hgt,hgt); float R=(.022+.020*r.x)*(.75+.75*z); float an=atan2(f.y,f.x)+sway*2.+r.y*6., fr=length(f); int np=5+i%3; float3 pc=i%4==0?float3(.99,.93,.82):(i%4==1?float3(.93,.45,.30):(i%4==2?float3(.98,.74,.38):float3(.80,.36,.42))); if(fr<R*1.8){ float sf=length(f+float2(-.005,.009)); c*=1-.28*smoothstep(R*1.15,R*.7,sf); for(int o=0;o<2;o++){ float R2=R*(o==0?1.:.66)*(.70+.30*pow(abs(cos((an+o*.6)*np*.5)),.7)); c=mix(c,pc*(o==0?.90:1.06)*(.9+.12*cos(an*np)),smoothstep(.0012,-.0012,fr-R2)); } c=mix(c,i%4==2?float3(.55,.26,.17):float3(1.,.80,.42),smoothstep(.0012,-.0012,fr-R*.24)); } }
    c*=1-.30*exp(-max(d,0.)*60.)*step(0.,d); c=mix(c,H[l]*(1+.10*smoothstep(-.02,.0,d)-.12*smoothstep(0.,-.25,d)),smoothstep(.001,-.001,d)); }
  for(int i=0;i<4;i++){ float2 r=h2(float2(i,61.)); float2 o=float2((r.x-.5)*.9+.34*sin(a+i*1.7),.02+.13*sin(a*2.+i*2.3)+.1*r.y); float2 v=p-o; if(length(v)>.05) continue; float t=.5*cos(a+i*1.7); v=float2(v.x*cos(t)+v.y*sin(t),-v.x*sin(t)+v.y*cos(t)); float fl=.35+.65*abs(sin(a*26.+i)); float2 w=float2(abs(v.x)/fl,v.y); float d=min(length((w-float2(.013,.007))*float2(1.,1.1))-.0125,length(w-float2(.010,-.008))-.0085); c=mix(c,i%2?float3(1.,.86,.62):float3(.98,.96,.90),smoothstep(.001,-.001,d)); c=mix(c,float3(.25,.12,.10),smoothstep(.001,-.001,rbox(v,float2(.0014,.012),.001))); }
  return pow(max(c*pap,0.),1.75)*1.12; }

// 30 Robot workshop: a line that builds little robots (AI set)
float3 robots(float2 p, float ph){ float a=TAU*ph; const int N=10; const float P=.42; float T=ph*N, cy2=floor(T), t=T-cy2; float mv=smoothstep(.0,.34,t); mv+=.05*sin(clamp((t-.24)/.22,0.,1.)*3.14159)*1.; // glides on, runs a little past, settles
  float3 c=mix(float3(.16,.30,.36),float3(.09,.17,.24),smoothstep(-.3,.5,p.y)); float2 g=abs(fract(p*5.+float2(0,.1))-.5); c*=1-.10*smoothstep(.47,.49,max(g.x,g.y)); 
  for(int i=0;i<4;i++){ float2 o=float2(-.66+.44*i,.30); float d=rbox(p-o,float2(.105,.075),.02); c=mix(c,float3(.05,.10,.14),smoothstep(.0012,-.0012,d-.008)); if(d<0){ float2 v=p-o; float gg=.5+.5*sin(v.x*70.-a*10.*(1+i%2)+i)*sin(v.x*31.+a*6.); float3 sc=float3(.05,.20,.22); if(i%2==0) sc+=float3(.2,.95,.75)*smoothstep(.006,.001,abs(v.y-(gg-.5)*.08)); else { float bx=floor((v.x+.1)/.02); float h=.02+.10*(.5+.5*sin(bx*2.1+a*(2+int(bx)%3))); sc+=float3(1.,.62,.25)*step(v.y+.065,h)*step(.15,fract((v.x+.1)/.02))*.9; } c=sc; } }
  for(int i=0;i<3;i++){ float2 o=float2(-.88+.88*i,.12); float2 v=p-o; float th=a*(i%2?1.:-1.)*2.; float an=atan2(v.y,v.x)+th; float r=length(v); float tt=.105+.014*smoothstep(-.3,.3,cos(an*12.)); c=mix(c,float3(.11,.21,.28),smoothstep(.001,-.001,r-tt)); c=mix(c,float3(.14,.26,.32),smoothstep(.001,-.001,abs(r-.055)-.012)); }
  float by=-.235; c=mix(c,float3(.05,.07,.10),smoothstep(.001,-.001,rbox(p-float2(0,by-.040),float2(1.2,.040),.0))); float bx=(p.x-(cy2+mv)*P)/.06; if(p.y<by&&p.y>by-.022) c=mix(float3(.23,.26,.31),float3(.30,.34,.40),step(.5,fract(bx))); if(p.y<by-.022&&p.y>by-.08){ float2 v=float2((fract(p.x/.14)-.5)*.14,p.y-by+.050); float r=length(v); float an=atan2(v.y,v.x)+(cy2+mv)*TAU*3.; /* 30 whole turns a loop */ c=mix(c,float3(.42,.47,.54)*(.8+.25*step(0.,cos(an*3.))),smoothstep(.001,-.001,r-.022)); c=mix(c,float3(.12),smoothstep(.001,-.001,r-.007)); } if(p.y<by-.08){ c=mix(float3(.10,.16,.21),float3(.05,.08,.12),smoothstep(by-.08,-.5,p.y)); float hz=fract((p.x+p.y)*9.); if(p.y>by-.108) c=hz<.5?float3(.95,.70,.22):float3(.12,.12,.14); }
  const float3 C[5]={float3(.95,.45,.32),float3(.30,.68,.88),float3(.98,.76,.34),float3(.52,.78,.52),float3(.72,.55,.92)};
  for(int s=-3;s<=2;s++){ float x=(s+mv)*P; float id=md(float2(cy2-s),float2(N)).x; float st=s+(t>.34?1.:0.); // station it stands at once it has stopped: -1 head, 0 paint, 1 wakes up
    float2 v=p-float2(x,by); if(abs(v.x)>.21||v.y>.42||v.y<-.01) continue; int S=s+1; float work=smoothstep(.40,.62,t); float head=S>-1?1.:(S==-1?step(.60,t):0.); float paint=S>0?1.:(S==0?smoothstep(.42,.80,t):0.); float awake=S>1?1.:(S==1?smoothstep(.45,.55,t):0.); float land=S==-1?exp(-max(t-.60,0.)*14.)*step(.60,t):0.; float hop=S==1?.055*sin(3.14159*clamp((t-.60)/.24,0.,1.)):0.; float lean=.10*sin(3.14159*clamp(t/.34,0.,1.))-.05*sin(6.2832*clamp((t-.30)/.3,0.,1.)); v.y-=hop; v.x+=lean*v.y; v.y/=1-.10*land; 
    float3 raw=float3(.62,.67,.72), col=mix(raw,C[int(id)%5],smoothstep(-.02,.02,paint*.34-v.y+.0)); float lt=.86+.30*smoothstep(-.09,.09,-v.x+v.y*.5-.05);
    for(int k=-1;k<=1;k+=2){ c=mix(c,float3(.20,.23,.28),smoothstep(.001,-.001,rbox(v-float2(k*.040,.020),float2(.017,.022),.008))); } 
    for(int k=-1;k<=1;k+=2){ float wv=S>=1&&k==1?awake*(1.9+.45*sin(a*N*4.)):0.; if(S>1&&k==1) wv=1.9+.45*sin(a*N*4.)*smoothstep(1.,.5,t); float2 av=v-float2(k*.082,.120); av.x*=k; av=float2(av.x*cos(wv)+av.y*sin(wv),-av.x*sin(wv)+av.y*cos(wv)); c=mix(c,raw*.75*lt,smoothstep(.001,-.001,rbox(av-float2(.012,-.030),float2(.012,.038),.012))); c=mix(c,col*lt,smoothstep(.001,-.001,length(av-float2(.012,-.066))-.017)); }
    float bd=rbox(v-float2(0,.092),float2(.076,.058),.022); c=mix(c,col*lt,smoothstep(.001,-.001,bd)); c=mix(c,col*lt*.72,smoothstep(.001,-.001,rbox(v-float2(0,.092),float2(.040,.030),.008))); for(int k=0;k<3;k++) c=mix(c,mix(float3(.25,.28,.32),k==0?float3(.4,1.,.6):(k==1?float3(1.,.85,.4):float3(1.,.45,.4)),awake*(.5+.5*sin(a*N*3.+k*2.1))),smoothstep(.001,-.001,length(v-float2((k-1)*.022,.092))-.0065));
    if(head>0){ float2 hv=v-float2(0,.206+.004*sin(a*N*2.)*awake); float an=rbox(hv-float2(0,.064),float2(.003,.018),.002); c=mix(c,float3(.35,.40,.46),smoothstep(.001,-.001,an)); float bl=length(hv-float2(0,.088)); c=mix(c,mix(float3(.45,.48,.52),float3(1.,.55,.35),awake),smoothstep(.001,-.001,bl-.011)); c+=float3(1.,.5,.3)*.35*awake*exp(-bl*46.)*(.6+.4*sin(a*N*2.)); c=mix(c,float3(.30,.34,.40),smoothstep(.001,-.001,rbox(hv,float2(.086,.016),.008))); c=mix(c,col*lt*1.04,smoothstep(.001,-.001,rbox(hv,float2(.074,.046),.024))); float fd=rbox(hv+float2(0,.002),float2(.056,.030),.016); c=mix(c,float3(.045,.07,.10),smoothstep(.001,-.001,fd)); float bk=max(smoothstep(.0,.05,abs(t-.92)),.12); for(int k=-1;k<=1;k+=2){ float2 ev=(hv-float2(k*.024,.002))/float2(1,bk); float ed=length(ev*float2(1.,.85)); c=mix(c,float3(.55,1.,.95),awake*smoothstep(.0098,.0080,ed)); c+=float3(.2,.8,.8)*.30*awake*exp(-ed*60.); } float sm=abs(length(hv-float2(0,-.006))-.012)-.0018; if(hv.y<-.012) c=mix(c,float3(.55,1.,.95),awake*smoothstep(.001,-.001,sm)); } }
  // station 1: a claw brings the head down
  { float dn=smoothstep(.36,.58,t)-smoothstep(.66,.90,t); float y=mix(.62,by+.206+.052,dn); float2 v=p-float2(-P,0); c=mix(c,float3(.30,.35,.42),smoothstep(.001,-.001,max(abs(v.x)-.010,y+.03-v.y))); c=mix(c,float3(.95,.70,.22),smoothstep(.001,-.001,rbox(v-float2(0,y+.028),float2(.050,.013),.006))); float op=t>.60?.012*smoothstep(.60,.66,t):0.; for(int k=-1;k<=1;k+=2) c=mix(c,float3(.72,.77,.82),smoothstep(.001,-.001,rbox(v-float2(k*(.080+op),y-.004),float2(.006,.034),.005))); c=mix(c,float3(.72,.77,.82),smoothstep(.001,-.001,rbox(v-float2(0,y+.026),float2(.086+op,.006),.004))); if(t<.60){ float2 hv=v-float2(0,y-.052); c=mix(c,float3(.35,.40,.46),smoothstep(.001,-.001,rbox(hv-float2(0,.058),float2(.003,.012),.002))); c=mix(c,float3(.30,.34,.40),smoothstep(.001,-.001,rbox(hv,float2(.086,.016),.008))); c=mix(c,float3(.66,.71,.76),smoothstep(.001,-.001,rbox(hv,float2(.074,.046),.024))); c=mix(c,float3(.045,.07,.10),smoothstep(.001,-.001,rbox(hv+float2(0,.002),float2(.056,.030),.016))); } }
  // station 2: paint sprayers on both sides, rising
  { float on=smoothstep(.38,.44,t)*smoothstep(.88,.80,t); float y=by+.02+.26*smoothstep(.42,.80,t)*(1-smoothstep(.86,1.,t)); float id=md(float2(cy2+1.),float2(N)).x; float3 pc=mix(C[int(md(float2(cy2),float2(N)).x)%5],C[int(id)%5],smoothstep(0.,.3,t)); for(int k=-1;k<=1;k+=2){ float2 v=p; v.x*=k; c=mix(c,float3(.24,.29,.35),smoothstep(.001,-.001,rbox(v-float2(.168,by+.17),float2(.006,.17),.003))); float2 q=v-float2(.158,y); c=mix(c,float3(.80,.84,.88),smoothstep(.001,-.001,rbox(q,float2(.020,.014),.005))); c=mix(c,pc,smoothstep(.001,-.001,rbox(q-float2(.014,.024),float2(.010,.014),.004))); float u=(.138-v.x)/.07; if(u>0&&u<1){ float w=.004+.030*u; float n=vn(float2(u*6.-ph*N*30.,(p.y-y)*90.),float2(300,BIG.y)); c=mix(c,pc*1.1,on*smoothstep(w,w*.3,abs(p.y-y))*(1-u)*(.4+.6*n)); } } }
  // station 3: a lamp that switches the robot on
  { float2 v=p-float2(P,.0); float on=smoothstep(.42,.50,t)*smoothstep(1.,.86,t); float y=.205; c=mix(c,float3(.30,.35,.42),smoothstep(.001,-.001,max(abs(v.x)-.006,y-v.y))); float d=max(abs(v.x)-.020-.9*max(y+.03-v.y,0.),abs(v.y-y)-.030); c=mix(c,float3(.90,.42,.30),smoothstep(.001,-.001,d)); float cone=smoothstep(.0,.03,.055+(y-.03-v.y)*.32-abs(v.x))*step(v.y,y-.03)*step(by,v.y); c+=float3(1.,.86,.50)*.22*cone*on*smoothstep(-.35,.17,v.y); for(int k=0;k<6;k++){ float an=k*1.047+.3; float bu=clamp((t-.50)/.25,0.,1.); float2 sp=v-float2(0,by+.21)-float2(cos(an),sin(an))*(.10+.07*bu); c+=float3(1.,.9,.5)*step(.001,bu)*(1-bu)*smoothstep(.007,.002,length(sp)); } }
  return pow(max(c,0.),1.7)*1.35; }

float3 aces(float3 x){ return clamp((x*(2.51*x+.03))/(x*(2.43*x+.59)+.14),0.,1.); }

// contrast of each scene, dawn/day/dusk/night where it has them
float contrast(int s, int m){
  if(s==1) return float4(1.5,1.5,1.7,1.7)[m]; if(s==2) return float4(2.,1.7,1.9,1.5)[m]; if(s==5) return float4(1.9,1.8,1.7,1.35)[m]; if(s==6) return float4(1.6,1.6,1.6,1.3)[m];
  const float k[31]={1.12,0,0,1.12,1.35,0,0,1.5,1.6,1.35,1.6,1.3,1.25,1.75,1.65,1.9,1.55,1.7,1.6,1.6,1.35,1.35,1.3,1.4,1.35,1.2,1.3,1.,1.3,1.,1.};
  return k[s];
}
// true where a first-pass pixel differs from a neighbour, so it needs more samples
bool edge(texture2d<float,access::read> t, uint2 id, float2 res){ float3 c=t.read(id).rgb, d=0; int2 o[8]={int2(1,0),int2(-1,0),int2(0,1),int2(0,-1),int2(1,1),int2(-1,1),int2(1,-1),int2(-1,-1)}; for(int i=0;i<8;i++) d=max(d,abs(t.read(uint2(clamp(int2(id)+o[i],int2(0),int2(res)-1))).rgb-c)); return max(d.x,max(d.y,d.z))>.022; }
kernel void render(texture2d<float,access::write> out [[texture(0)]], texture2d<float,access::read> first [[texture(1)]], constant U& u [[buffer(0)]], uint2 id [[thread_position_in_grid]]){
  float3 c=0; if(u.pass==2&&!edge(first,id,u.res)){ out.write(first.read(id),id); return; } int aa=(u.scene==2||u.scene==1||u.pass==1)?1:2; float ph=u.ph; int m=u.mood;
  for(int y=0;y<aa;y++) for(int x=0;x<aa;x++){
    float2 f=float2(id)+(float2(x,y)+.5)/aa; float2 p=(f-.5*u.res)/u.res.y; p.y=-p.y; float3 k;
    switch(u.scene){ case 0:k=aurora(p,ph);break; case 1:k=tide(p,ph,m);break; case 2:k=cloudline(p,ph,float2(id),m);break; case 3:k=silk(p,ph);break; case 4:k=abyss(p,ph);break; case 5:k=ridgeline(p,ph,m);break;
      case 6:k=snowfall(p,ph,m);break; case 7:k=fireflies(p,ph);break; case 8:k=rain(p,ph);break; case 9:k=neon(p,ph);break; case 10:k=warp(p,ph);break; case 11:k=lava(p,ph);break; case 12:k=planet(p,ph);break;
      case 13:k=contour(p,ph);break; case 14:k=blocks(p,ph);break; case 15:k=ember(p,ph);break; case 16:k=clay(p,ph);break; case 17:k=nightshift(p,ph);break; case 18:k=orb(p,ph);break; case 19:k=twins(p,ph);break;
      case 20:k=koi(p,ph);break; case 21:k=lanterns(p,ph);break; case 22:k=train(p,ph);break; case 23:k=island(p,ph);break; case 24:k=jelly(p,ph);break; case 25:k=pixels(p,ph);break;
      case 26:k=net(p,ph);break; case 27:k=chat(p,ph);break; case 28:k=ribbons(p,ph);break; case 29:k=garden(p,ph);break; default:k=robots(p,ph);}
    c+=k;
  }
  c/=aa*aa; float2 q=float2(id)/u.res-.5; c*=1-.35*dot(q,q);
  c=pow(aces(pow(max(c,0.),contrast(u.scene,m))*(u.scene==2?.62:.86)),1/2.2);
  c+=(h1(float2(id)+.5)-.5)/700.; // hides banding
  out.write(float4(saturate(c),1),id);
}
