#include <metal_stdlib>
using namespace metal;

// Positions, light panels, caustic footprints and rail profiles all share world metres.
constant float pi = 3.14159265359f;
struct Uniforms {
    float4 eye, fwd, right, up, lens, size;
    float4 tip, shaft, east, north;
    float4 pockets[6];
    float4 balls[22];
    float4 spinX, spinY, spinZ;
};
struct MeshIn { float4 p, n, uv; };
struct Out {
    float4 p [[position]];
    float3 world;
    float3 n;
    float4 uv;
    float aux;
    int material [[flat]];
    int ball [[flat]];
};
struct Full { float4 p [[position]]; float2 uv; };

float hash21(float2 p) {
    float3 q = fract(float3(p.xyx)*float3(.1031,.1030,.0973));
    q += dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise(float2 uv) {
    float2 i=floor(uv), f=fract(uv);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+float2(1,0)),f.x),
               mix(hash21(i+float2(0,1)),hash21(i+1.0),f.x),f.y);
}
float sq(float x){return x*x;}
float sq2(float2 v){return dot(v,v);}
float3 ballColor(int i) {
    if (i==0) return float3(1.0,.976,.894);
    if (i==16) return float3(1.0,.779,.045);
    if (i==17) return float3(.028,.429,.254);
    if (i==18) return float3(.573,.246,.076);
    if (i==19) return float3(.035,.322,.906);
    if (i==20) return float3(1.0,.452,.63);
    if (i==21) return float3(.024,.033,.060);
    return float3(.838,.012,.038);
}
float3 lamp(float3 light,float3 p) {return normalize(light - p);}
float3 sheen(float3 rd,float3 wp) {
    // Real reflected ceiling rig. Two banks of six luminous rectangular diffusers.
    if (rd.z <= .01) return 0;
    float2 q = wp.xy + rd.xy*((1.57-wp.z)/rd.z);
    float2 a = abs(q);
    float2 d = abs(a-float2(.48,.82))-float2(.145,.756);
    float panel = (1.0-smoothstep(-.031,.046,max(d.x,d.y)));
    float gap = abs(fract(q.y/.29583)-.5);
    float3 soft = float3(.044,.044,.042) * exp(-max(0.f,max(d.x,d.y))*4);
    float3 hit = panel*(1.0-.57*smoothstep(.405,.50,gap))*float3(1.04,1.03,.99);
    // Suspended small, cool spectator lights on the outer truss.
    float2 u = abs(fract(q*.32)-.5);
    float m = max(abs(q.x)*.77,abs(q.y)*.48);
    float tiny = exp(-sq2(u)*3200)*smoothstep(1.1,1.6,m)*(1-smoothstep(2.7,5.4,m));
    return soft+hit+float3(.76,.86,1.00)*tiny;
}
float4 clipPoint(float3 x,constant Uniforms &c) {
    float3 v = x - c.eye.xyz;
    float z = dot(v,c.fwd.xyz);
    float2 xy = float2(dot(v,c.right.xyz)/c.fwd.w,dot(v,c.up.xyz))/c.eye.w;
    float w = c.lens.z > 0.5 ? 1.0 : z;
    float depth = c.lens.z > 0.5 ? z*.03125 : (z-0.008)*1.00016;
    return float4(xy+w*float2(c.right.w,c.up.w),depth,w);
}
vertex Full flatVS(uint i [[vertex_id]]) {
    float2 a=float2((i<<1)&2,i&2);
    return {float4(a*2.0-1.0,.999999,1),float2(a.x,1.0-a.y)};
}

vertex Out meshVS(const device MeshIn *verts [[buffer(0)]],constant Uniforms &c [[buffer(1)]],
                  uint i [[vertex_id]], uint inst [[instance_id]]) {
    MeshIn v = verts[i];
    int m = int(v.p.w);
    float3 q=v.p.xyz, n=v.n.xyz;
    if (m==8) {
        q += c.balls[inst].xyz;
        if (c.balls[inst].w < .5) q = c.eye.xyz-c.fwd.xyz;
    } else if (m>8) {
        float3x3 basis = float3x3(c.east.xyz,c.north.xyz,c.shaft.xyz);
        q = c.tip.xyz + basis*q;
        n = basis*n;
    }
    return {clipPoint(q,c),q,n,v.uv,v.n.w,m,int(inst)};
}

constexpr sampler venueSampler(address::clamp_to_edge,filter::linear,mip_filter::linear);
constexpr sampler wrapSampler(address::repeat,filter::linear,mip_filter::linear);
float3 auditorium(float3 d, float3 o,texture2d<float> arena, texture2d<float> sign, float blur, float style) {
    float a = max(.00001,dot(d.xy,d.xy));
    float b = dot(o.xy,d.xy);
    float t = (sqrt(max(.0001,b*b+a*(sq(5.22)-dot(o.xy,o.xy))))-b)/a;
    float3 p = o+d*t;
    float u = atan2(p.x,p.y)*(.5/pi);
    float s = fract(u*4.0+0.5);
    float v = 1.0 - (p.z-.18)/3.30;
    float3 c = arena.sample(venueSampler,float2(s,v),level(blur)).rgb;
    c *= smoothstep(-.06,.085,v)*(.80+.23*style);
    if (p.z < .49) {
        float z = (p.z+.8)/1.29;
        float3 velvet = float3(.028,.061,.108)*(0.72+0.48*z);
        float trim = exp(-sq((p.z-.42)*105)) + .5*exp(-sq((p.z+.305)*80));
        float lights = 0.13*pow(abs(cos(u*16*pi)),12.0);
        velvet += lights*float3(.14,.29,.5);
        float2 logoUV = float2((fract(u*8.0+.5)-.5)*1.26+.5,(.35-p.z)/.55);
        float3 print = sign.sample(venueSampler,logoUV,level(max(0.f,blur-1.15f))).rgb;
        c = velvet+float3(.92,.69,.345)*trim+print*.48;
        if (d.z < -.00001 && p.z < -.82) {
            float2 floorP = o.xy + d.xy*((-.82-o.z)/d.z);
            float edge = length(max(abs(floorP)-float2(.96,1.84),0.0));
            float glow = exp(-sq((edge-1.2)*1.35));
            float rug = noise(floorP*54.0)*.034+noise(floorP*4.3)*.017;
            float ring = 1.0-smoothstep(.002,.010,abs(edge-1.03));
            float3 base = mix(float3(.035,.054,.102),float3(.082,.154,.261),glow) * (.84+style*.18);
            c = (base + rug + ring*float3(.145,.122,.05))*smoothstep(.0,.34,edge);
        }
    }
    return c;
}
fragment half4 backdrop(Full f [[stage_in]],constant Uniforms &c [[buffer(1)]],
                        texture2d<float> arena [[texture(0)]], texture2d<float> sign [[texture(1)]]) {
    float2 xy = (float2(f.uv.x,1-f.uv.y)*2.0-1.0)-float2(c.right.w,c.up.w);
    float3 off = (xy.x*c.fwd.w*c.right.xyz + xy.y*c.up.xyz)*c.eye.w;
    float3 eye = c.eye.xyz+off*c.lens.z;
    float3 d = normalize(c.fwd.xyz+off*(1-c.lens.z));
    float blur = 1.26 + (1.-smoothstep(.03,.8,-d.z)) * 1.25 + .58*c.lens.y;
    float3 col = auditorium(d,eye,arena,sign,blur,c.lens.w);
    return half4(half3(col),half(c.lens.y*.85));
}

float grain(float2 p,float2 pixel) {
    float tex = noise(p*float2(305,591));
    float f = hash21(pixel)-.5;
    return .023*(tex-.5)+f*.040;
}
float3 baize(float3 wp,float2 screen,constant Uniforms &c) {
    float2 p = wp.xy;
    float2 ab = abs(p);
    float2 border = c.size.xy-ab;
    float nearCushion = min(border.x,border.y);
    float pocketDist = 10.0;
    for (int i=0;i<6;i++) {
        float4 pocket=c.pockets[i];
        float r = length(p-pocket.xy)-pocket.z;
        if(r < 0.0) discard_fragment();
        pocketDist = min(pocketDist,r);
    }
    if (nearCushion < 0.0 && pocketDist > .014) discard_fragment();
    float dx = max(border.x,.0);
    float dy = max(border.y,.0);
    float occlude = 1.0-.31*exp(-dx*47.0)-.28*exp(-dy*40.0);
    occlude *= 1.0-.72*exp(-pocketDist*188.);
    float light = 1.00 - .09*sq(p.x/.889) - .081*sq(p.y/1.785)
                        + .044*exp(-sq2(float2(p.x,ab.y-.82))*3.1);
    float field = noise(p*4.)*.021+noise(p*float2(87,29))*.014;
    float3 colour = mix(float3(.023,.486,.257),float3(.034,.523,.267),c.lens.w*.74) * (light+field + 0.034*noise(p*float2(23,10)));
    float ballShadow = 1.0;
    for (int i=0;i<22;i++) {
        float4 ball=c.balls[i];
        float2 diff = p-ball.xy;
        float r2=dot(diff,diff);
        if (ball.w<.5 || r2>.016) continue;
        float shade = .54*exp(-r2*1550.)+.41*exp(-r2*9900.);
        float2 delta = diff - ball.xy*.018;
        float2 g = abs(delta)-float2(.009,.014);
        shade += .16*exp(-sq2(g)*1220.)+.06*exp(-r2*275.);
        ballShadow *= (1.0-min(.97,shade)*smoothstep(-.013,.012,ball.z));
    }
    float line = abs(p.y-c.size.w);
    float ring = abs(length(float2(p.x,p.y-c.size.w))-.292);
    if (p.y<c.size.w) line = min(line,ring);
    float width = max(.00017,min(.008,fwidth(p.y)*.88));
    float paint = (1.-smoothstep(.0009,.0009+width,line))*min(1.0,.0023/width);
    float spot = min(length(float2(ab.x-.292,p.y-c.size.w)),length(float2(ab.x,p.y-c.size.w)));
    spot = min(spot,min(length(p),min(length(p-float2(0,c.size.y*.5)),length(p-float2(0,c.size.y-.324)))));
    colour = mix(colour,float3(.798,.885,.744),paint*.76);
    colour *= .55+.45*smoothstep(.004,.0055,spot);
    float fibre = grain(p,screen);
    colour += fibre*float3(.73,1.0,.72);
    if (c.tip.w > 0.0) {
        float u = clamp(dot(p-c.tip.xy,c.shaft.xy)/max(.01,sq2(c.shaft.xy)),0.,1.44);
        float h = c.tip.z+u*c.shaft.z;
        float s = length(p-c.tip.xy-u*c.shaft.xy);
        ballShadow *= 1.-.34*exp(-sq(s/(.006+h*.38)))*exp(-h*8.0);
    }
    return colour * occlude * max(.082,ballShadow);
}

float3 phenolic(int id, float3 wp, float3 n, float3 eyeDir,
                constant Uniforms &u,texture2d<float> arena) {
    float3 c = ballColor(id);
    float3 r = reflect(-eyeDir,n);
    float fr = pow(max(0.0,1.0-dot(n,eyeDir)),4.0);
    float3 base = c;
    if (id==0 && u.spinX.w>0.5) {
        float3 marks = abs(float3(dot(n,u.spinX.xyz),dot(n,u.spinY.xyz),dot(n,u.spinZ.xyz)));
        float dotMask = smoothstep(.9937,.9955,max(marks.x,max(marks.y,marks.z)));
        base = mix(base,float3(.74,.02,.026),dotMask);
    }
    float sun = saturate(dot(n,lamp(float3(-.88,-.57,1.50),wp)));
    float fill = saturate(dot(n,lamp(float3(.87,1.01,1.42),wp)));
    float diffuse = .54+.31*sun+.255*fill+.23*n.z;
    float3 body = base*diffuse;
    body += max(n.z,0.0)*float3(.006,.012,.019);
    body += smoothstep(.30,1.0,sun)*float3(.076,.043,.041);
    body += float3(.007,.035,.019)*saturate(-n.z);
    body *= .29+.71*smoothstep(-.005,.020,wp.z);
    float3 sunPanels = sheen(r,wp);
    float vertical = atan2(r.z,length(r.xy));
    float2 skyUV = float2(fract(atan2(r.x,r.y)*(2/pi)+.5),.95-1.29*vertical);
    float3 env = arena.sample(venueSampler,skyUV,level(1.8)).rgb * smoothstep(-.06,.03,r.z);
    env *= 1.-smoothstep(.32,.92,r.z);
    env += float3(.018,.262,.14)*(1.-smoothstep(-.65,.11,r.z));
    float band = exp(-sq((r.z-.28)*12.0)) + .65*exp(-sq((r.z-.08)*32.0));
    env += band*float3(.063,.086,.145);
    float ao = 1.;
    float nearby = .9;
    int reflected = -1;
    float side = .0;
    for (int i=0;i<22;i++) {
        if(i==id || u.balls[i].w<.5) continue;
        float3 b = u.balls[i].xyz-wp;
        float b2 = dot(b,b);
        if(b2>.25) continue;
        float a = dot(b,r);
        float k = sq(u.size.z) - (b2-a*a);
        if (a>0 && k>0.) {
            float t=a-sqrt(k);
            if(t<nearby) {nearby=t;reflected=i;side=saturate((t*r.z-b.z)*38.+.33);}
        }
        if (b2<.0081) {
            ao *= 1.-.74*saturate(dot(b,n)*rsqrt(b2))*exp(-max(0.0,sqrt(b2)-u.size.z)*99.);
        }
    }
    if(reflected!=-1) {
        env = mix(env,ballColor(reflected)*(.45+.66*side),.83);
        sunPanels*=.16;
    }
    float dark = id==21 ? .21 : .0;
    float3 reflectedColor = env*(.21+.39*fr+dark);
    body = body*ao*(1.-.21*fr)+reflectedColor+float3(.083,.113,.138)*fr;
    float bloom = exp(-sq((r.z-.87)*7))*smoothstep(.5,1.,r.z);
    body += float3(.051,.059,.066)*bloom;
    return body+sunPanels*.86;
}
float3 trim(int m,float3 p,float3 n,float3 v,float2 uv,float aux,float2 screen) {
    float3 r = reflect(-v,n);
    float facing = saturate(dot(n,normalize(float3(-.3,-.2,1.0))));
    float f = pow(1.-saturate(dot(n,v)),3.);
    float l = .42+.58*facing;
    float3 lamps = sheen(r,p);
    if (m==2) {
        float3 cloth = float3(.043,.485,.285)*(.48+.51*facing);
        return (cloth+grain(p.xy+p.z,screen)*.76)*(.52+.48*smoothstep(.0,.034,p.z))+.02*f;
    }
    if (m==3) {
        float p1 = noise(uv*float2(3.,125.));
        float p2 = noise(uv*float2(41.,950.)+p1*5.);
        float3 wood = mix(float3(.074,.028,.022),float3(.33,.121,.058),p1*.47+p2*.29);
        float rail = smoothstep(.045,.05,uv.y)*(1-smoothstep(.107,.112,uv.y));
        wood *= 1.-rail*.18;
        return wood*l+.32*lamps+.098*f+float3(.032,.04,.05)*facing;
    }
    if(m==4 || m==10) {
        float shine = pow(abs(r.z),5.)*.71+pow(saturate(r.x),12.)*.5;
        return float3(.816,.555,.20)*(.57+.25*l+shine)+lamps*.69;
    }
    if(m==5) {
        float patina = noise(uv*float2(46.,1430.));
        float stitch = smoothstep(.35,.45,abs(fract(uv.x*13.0)-.5))*exp(-sq((uv.y-.009)*800));
        float h = smoothstep(-.036,.042,p.z);
        return mix(float3(.12,.054,.028),float3(.692,.436,.226),h)*(.74+.24*facing+.16*patina)+
               stitch*.22+.07*lamps+.025*f+grain(p.xy,screen)*.64;
    }
    if(m==6) {
        float net=saturate(1.-min(abs(sin(uv.x*12.+uv.y*198.)),abs(sin(uv.x*12.-uv.y*198.)))*3.);
        return float3(.015,.019,.026)+float3(.21,.175,.105)*net*smoothstep(-.068,-.011,p.z)*(1.-smoothstep(-.017,-.003,p.z));
    }
    if(m==9) {
        float angle=uv.x;
        float a=noise(float2(10.*angle,uv.y*4.));
        float grain=sin(266.*angle+3.*a);
        float figure=noise(float2(angle*104.+a,uv.y*1.4));
        float3 ash=mix(float3(.664,.458,.231),float3(.992,.87,.589),figure*.27+a*.39+.06*grain);
        float3 lacquer = float3(.082,.040,.021);
        float splice = smoothstep(.77,.775,uv.y+.116*cos(angle*4.));
        return mix(ash,lacquer,splice)*(.42+.56*facing)+.14*lamps+.028*f;
    }
    if(m==11) return mix(float3(.06,.04,.031),float3(.092,.315,.42),1.-smoothstep(.0009,.0015,uv.y))*l;
    return float3(.048,.025,.012)+.3*lamps;
}
fragment half4 shade(Out f [[stage_in]],constant Uniforms &c [[buffer(1)]],texture2d<float> arena [[texture(0)]]) {
    float3 n=normalize(f.n);
    float3 v = c.lens.z>.5 ? -c.fwd.xyz : normalize(c.eye.xyz-f.world);
    int m = f.material;
    float3 rgb = 0;
    if (m==1) rgb = baize(f.world,f.p.xy,c);
    else if (m==8) rgb = phenolic(f.ball,f.world,n,v,c,arena);
    else rgb = trim(m,f.world,n,v,f.uv.xy,f.aux,f.p.xy);
    float z=dot(f.world-c.eye.xyz,c.fwd.xyz);
    float blur = saturate(abs(1.-c.lens.x/max(.005,z))*1.85-.085)*c.lens.y;
    return half4(half3(rgb),half(blur));
}
fragment half4 resolve(Full f [[stage_in]],texture2d<float> colour [[texture(0)]],constant Uniforms &c [[buffer(1)]]) {
    float2 uv=f.uv;
    float4 raw=colour.sample(venueSampler,uv);
    float3 col=raw.rgb;
    if (raw.a > .02 && c.lens.y>0.) {
        float2 centre = uv;
        float2 s = float2(1./c.fwd.w,1.)*raw.a*.010;
        float3 sum = col;
        float cnt=1;
        float2 q=float2(.031,.96);
        for(int i=1;i<=32;i++) {
            q = float2(-.737369*q.x-.67549*q.y,.67549*q.x-.737369*q.y);
            float4 b=colour.sample(venueSampler,centre+q*s*sqrt(float(i)/32.));
            float wt=.1+smoothstep(.0,.19,b.a)+dot(b.rgb,b.rgb)*.12;
            sum+=b.rgb*wt;
            cnt+=wt;
        }
        col=sum/cnt;
    }
    float vignette = 1.-(c.lens.y*.34+.134)*sq2(uv-.5);
    col = (col*1.028-.007)*vignette;
    return half4(half3(col),1);
}
