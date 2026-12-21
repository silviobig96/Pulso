#define PULSO_MOCK_PROCESSES 1
#include "Processes.c"
int main(void) {
    assert(pulsoApps(10)==3);
    assert(isnan(pulsoProcess(0).watts) && !strcmp(pulsoProcess(0).label,"Mac"));
    assert(pulsoProcess(0).awake && !pulsoProcess(1).awake);
    assert(!strcmp(pulsoProcess(1).label,"test-30"));
    step++;
    assert(pulsoApps(12)==3);
    PulseProcess proc=pulsoProcess(0);
    assert(proc.watts==2 && proc.cpu==25 && proc.memory==14 && proc.awake);
    proc=pulsoProcess(1);
    assert(proc.cpu==10 && isnan(proc.watts));
    assert(isnan(pulsoProcess(2).cpu) && isnan(pulsoProcess(2).watts));
    assert(pulsoProcess(-1).label==NULL && pulsoProcess(3).label==NULL);
    pulsoAppsReset();
    assert(pulsoProcess(0).label==NULL);
    assert(pulsoApps(21)==3 && isnan(pulsoProcess(0).cpu));
    pulsoAppsReset();
    puts("Procesos simulados · 11 comprobaciones superadas");
}
