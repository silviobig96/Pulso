#include "Compatibility.h"
#include <stdio.h>
#include <assert.h>
int main(void) {
    const char *ep[]={"Performance","Efficiency"}, *sp[]={"Super","Performance"};
    const char *sep[]={"Super","Performance","Efficiency"};
    const char *blank[]={NULL,"",NULL};
    int two[]={2,2}, three[]={1,2,3};
    double pct[]={10,20,30,40,50,NAN},means[3];
    for (int gen=1;gen<=6;gen++) {
        const char *variant[]={""," Pro"," Max"," Ultra"};
        for (int v=0;v<4;v++) {
            char name[32];
            snprintf(name,sizeof name,"Apple M%d%s",gen,variant[v]);
            assert(pulseIdentify(name)==gen*10+v);
        }
        PulseTopology t=pulseTopology(gen*10,2,two,ep,4,"PEPE");
        assert(t.total==4 && t.verified);
        pulseCoreMeans(&t,pct,means);
        assert(means[0]==30 && means[1]==20 && isnan(means[2]));
    }
    assert(pulseIdentify("Apple A18 Pro")==181);
    assert(!pulseIdentify("Apple M10") && !pulseIdentify("Apple M2 Max abc") && !pulseIdentify(NULL));
    assert(!pulseIdentify("Apple M7") && !pulseIdentify("Apple M"));
    PulseTopology t=pulseTopology(52,2,two,sp,4,"PMPM");
    assert(t.verified && !t.count[0] && t.count[1]==2 && t.count[2]==2);
    pulseCoreMeans(&t,pct,means);
    assert(isnan(means[0]) && means[1]==30 && means[2]==20);
    t=pulseTopology(60,3,three,sep,6,"PMEMEE");
    assert(t.verified && t.total==6);
    pulseCoreMeans(&t,pct,means);
    assert(means[0]==40 && means[1]==30 && means[2]==10);
    t=pulseTopology(60,3,three,blank,6,NULL);
    assert(t.total==6 && !t.verified && t.kind[5]==2);
    t=pulseTopology(22,2,two,blank,4,NULL);
    assert(t.total==4 && !t.verified && t.kind[0]==0);
    assert(pulseTopology(181,2,two,blank,4,"EEPP").verified);
    assert(!pulseTopology(51,2,two,blank,4,NULL).total);
    assert(!pulseTopology(0,2,two,blank,4,NULL).total);
    assert(pulseTopology(0,2,two,ep,4,"EEPP").verified);
    assert(!pulseTopology(60,3,three,sep,6,"EEEMXX").total);
    assert(!pulseTopology(60,3,three,sep,6,"EEEMPP").total);
    assert(!pulseTopology(22,2,two,ep,4,"EEMP").total);
    assert(!pulseTopology(22,2,two,ep,4,"xxxx").total);
    assert(!pulseTopology(22,2,two,ep,5,NULL).total);
    assert(!pulseTopology(22,2,two,ep,65,NULL).total);
    assert(!pulseTopology(22,4,two,ep,4,NULL).total);
    assert(!pulseTopology(22,0,two,ep,4,NULL).total);
    assert(!pulseTopology(22,2,two,(const char *[]){"Future","Efficiency"},4,NULL).total);
    assert(!pulseTopology(22,2,two,(const char *[]){"Efficiency","Performance"},4,NULL).total);
    assert(!pulseTopology(22,2,two,(const char *[]){"Performance",NULL},4,NULL).total);
    assert(!pulseTopology(22,2,two,(const char *[]){"Performance","Performance"},4,NULL).total);
    assert(pulseTopology(0,1,two,ep,2,"PP").verified);
    puts("Topología · perfiles M1–M6, A18 Pro, grupos mixtos y datos incompletos verificados");
}
