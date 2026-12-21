#define PULSO_MOCK_CLOCKS
#include "Clocks.c"
#include <assert.h>
#include <stdlib.h>

static const char *labels[] = {
    "OFF","P1","P2","P3","P4","P5","P6","P7","P8",
    "P9","P10","P11","P12","P13","P14","P15"
};
static int stateCount=16;
static const char *channelLabel="GPUPH";
static uint64_t duration[16];
static Dict fakeSample(CFTypeRef a, Dict b, CFTypeRef c) { return &fakeChannel; }
static Dict fakeDelta(Dict a, Dict b, CFTypeRef c) { return &fakeChannel; }
static CFStringRef fakeName(Dict d) { return channelLabel; }
static int fakeCount(Dict d) { return stateCount; }
static CFStringRef fakeState(Dict d,int i) { return labels[i]; }
static uint64_t fakeTicks(Dict d,int i) { assert(i>=0 && i<16); return duration[i]; }

static void setup(void) {
    static const unsigned mhz[8]={444,612,808,968,1110,1236,1338,1398};
    tried=ready=1;
    streams[1]=(Stream){.token=&fakeChannel,.subscribed=&fakeChannel};
    sample=fakeSample; delta=fakeDelta; channel=fakeName;
    count=fakeCount; state=fakeState; ticks=fakeTicks;
    fakeEntries=10; /* Leading and trailing zero records. */
    for (int i=0;i<8;i++) fakeTable[i+1][0]=mhz[i]*1000000U;
    loadTable(1,2,"voltage-states9");
    assert(tables[2].count==8);
}

static int checks;
static void check(const char *scenario, double want) {
    PulseHardware h={.mhzGPU=NAN,.gpu=20};
    pulsoClocks(&h,1);
    if (!(isnan(want) ? isnan(h.mhzGPU) : fabs(want-h.mhzGPU)<1e-6)) {
        fprintf(stderr,"GPU · %s · esperado %.6f, obtenido %.6f\n",scenario,want,h.mhzGPU);
        exit(1);
    }
    assert(h.gpu==20);
    checks++;
}
int main(void) {
    setup();
    /* GPUPH captured over two seconds on an M2 Max. */
    duration[0]=28576667; duration[1]=18859634; duration[2]=222498;
    duration[3]=153132; duration[4]=263948;
    check("primera muestra",NAN);
    check("captura M2 Max",455.86860597238496);
    memset(duration,0,sizeof duration);
    duration[0]=999;
    check("solo reposo",NAN);
    duration[3]=10;
    check("no desplazar P3 aunque P1 y P2 estén en cero",808);
    duration[8]=30;
    check("ponderar P3 y P8 sin contar OFF",1250.5);
    for (int i=9;i<=15;i++) {
        duration[i]=1;
        check("actividad fuera de tabla",NAN);
        duration[i]=0;
    }
    check("recuperación en el siguiente intervalo",1250.5);
    labels[2]="P1"; check("etiqueta duplicada",NAN);
    labels[2]="P02"; check("numeración inesperada",NAN);
    labels[2]=NULL; check("etiqueta ausente",NAN);
    labels[2]="P2"; labels[0]="P0"; check("sin OFF",NAN);
    labels[0]="OFF"; labels[15]="otro"; check("cola desconocida",NAN);
    labels[15]="P15"; stateCount=15; check("estructura distinta",NAN);
    stateCount=16; fakeChannels=2; check("varios canales GPUPH",NAN);
    fakeChannels=1; duration[3]=UINT64_MAX; check("contador inválido",NAN);
    duration[3]=0; check("P8 aislado",1398);
    stateCount=9; check("canal exacto previo",1398);
    labels[0]="IDLE"; check("IDLE en canal exacto",1398);
    labels[0]="DOWN"; check("DOWN en canal exacto",1398);
    labels[0]="OFF"; stateCount=8; check("menos estados que frecuencias",NAN);
    stateCount=16; fakeChannels=0; check("sin canales",NAN);
    fakeChannels=1;
    pulsoClocks(NULL,0);
    setup();
    check("reactivación sin reutilizar lecturas",NAN);
    check("reactivación segunda muestra",1398);
    tables[2].mhz[7]=1401;
    check("usar el valor real de la tabla del equipo",1401);
    tables[2].count=13;
    for (int i=8;i<13;i++) tables[2].mhz[i]=1410+10*(i-8);
    duration[8]=0; duration[13]=3;
    check("tabla de 13 entradas",1450);
    duration[14]=1; check("P14 sin correspondencia",NAN);
    duration[14]=duration[13]=0; duration[8]=1; tables[2].count=8;
    channelLabel="GPU0";
    check("ignorar canales distintos de GPUPH",NAN);
    /* Never relax the state-count check for either CPU cluster. */
    streams[0]=streams[1];
    memset(&streams[1],0,sizeof streams[1]);
    tables[0]=tables[1]=tables[2];
    for (int i=0;i<2;i++) {
        channelLabel=i ? "PCPU0" : "ECPU0";
        PulseHardware h={.mhzE=NAN,.mhzP=NAN,.mhzGPU=NAN};
        stateCount=16;
        pulsoClocks(&h,1);
        assert(isnan(h.mhzE) && isnan(h.mhzP) && isnan(h.mhzGPU));
        stateCount=9;
        pulsoClocks(&h,1);
        assert((i ? h.mhzP : h.mhzE)==1401 && isnan(h.mhzGPU));
        checks+=2;
    }
    pulsoClocks(NULL,0);
    fakeTable[4][0]=0;
    loadTable(1,2,"voltage-states9");
    assert(tables[2].count==0);
    printf("Frecuencias de GPU y CPU · %d escenarios y tabla incompleta verificados\n",checks);
    return 0;
}
