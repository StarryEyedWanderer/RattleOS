static void user_stats(void) {
    print("Gate mode: ");print(active_mode==1?"development reference only":"STRICT LOCKED");
    print(" | denied: ");dec(user_denied);print(" | executable mappings: ");dec(exec_maps);
    print(" | ring-3 entries: ");dec(user_runs);print(" | faults: ");dec(user_faults);
    print(" | timeouts: ");dec(user_timeouts);put('\n');
}
