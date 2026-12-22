// Shared actual policy-to-effect bridge, used by kernel and native mock.
extern uint32_t rattle_sys22_grant(uint32_t,uint32_t);
extern uint32_t rattle_sys22_route(uint32_t,uint32_t,uint64_t,uint64_t,uint64_t);
extern uint64_t rattle_sys22_reply(uint32_t,uint32_t);
extern uint32_t rattle_sys22_trace(uint32_t,uint64_t);
extern uint32_t rattle_irq_budget_after(uint32_t);
struct s22_grant {uint32_t cap,credits;};
struct s22_account {
    uint32_t cap,left,attempts,charged,emitted,denied,iofail;
    uint64_t first,last;
};
static int s22_init(struct s22_account *s,struct s22_grant g) {
    if(rattle_sys22_grant(g.cap,g.credits)!=1)return 0;
    *s=(struct s22_account){.cap=g.cap,.left=g.credits};return 1;
}
// Returns zero only for inconsistent internal context/trace. A request denial
// is a successful syscall handling with an explicit error in *out, not an effect.
static int s22_apply(struct s22_account *s,uint64_t nr,uint64_t a,uint64_t b,
                     int (*emit)(uint8_t),uint64_t *out) {
    if(s->attempts>=2||!out||!emit)return 0;
    uint32_t action=rattle_sys22_route(s->cap,s->left,nr,a,b);
    if(!action||action>7)return 0;
    uint32_t after=rattle_irq_budget_after(s->left);
    if(s->left) {
        if(after!=s->left-1||action==1)return 0;
        s->charged++;
    } else if(after||action!=1)return 0;
    s->left=after;
    if(action==6) {
        // Redundant trusted C check before narrowing a character or effect.
        if(s->cap!=2||nr!=2||a<32||a>126||b)return 0;
        if(emit((uint8_t)a))s->emitted++;
        else {action=8;s->iofail++;}
    }
    if(action<=4||action==8)s->denied++;
    uint64_t value=rattle_sys22_reply(action,after);
    s->attempts++;
    if(s->attempts==1)s->first=value;
    s->last=value;*out=value;return 1;
}
