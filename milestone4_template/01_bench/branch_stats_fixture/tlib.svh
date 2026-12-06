// Minimal local clock/reset helpers; NOT the TA-provided tlib.svh.
task automatic tsk_clk_gen(ref logic target_clk, input int period);
    target_clk = 1'b0;
    forever #(period/2) target_clk = ~target_clk;
endtask
task automatic tsk_rstn_gen(ref logic target_rstn, input int duration);
    target_rstn = 1'b0;
    #duration target_rstn = 1'b1;
endtask
task automatic tsk_timeout(input int duration);
    #duration $fatal(1, "Reporter fixture timed out");
endtask
