/* CPU-bound workers: no calls, CLI, HLT, or voluntary yield.
   Register and stack sentinels catch corruption across timer context switches.
   RDI is the task slot (1 or 2). */
.global worker_entry
.type worker_entry,@function
worker_entry:
    movq %rdi,%rbx
    movabsq $0x5241545400000000,%r12
    orq %rbx,%r12
    movq %r12,%r13
    notq %r13
    movq %r12,(%rsp)
worker_loop:
    cmpq $1,%rbx
    jb worker_bad
    cmpq $2,%rbx
    ja worker_bad
    cmpq %rdi,%rbx
    jne worker_bad
    movabsq $0x5241545400000000,%rax
    orq %rbx,%rax
    cmpq %rax,%r12
    jne worker_bad
    notq %rax
    cmpq %rax,%r13
    jne worker_bad
    cmpq %r12,(%rsp)
    jne worker_bad
    leaq worker_counts(%rip),%rax
    incq (%rax,%rbx,8)
    pause
    jmp worker_loop
worker_bad:
    cli
    andq $-16,%rsp
    call worker_corruption
    ud2
.size worker_entry,.-worker_entry

