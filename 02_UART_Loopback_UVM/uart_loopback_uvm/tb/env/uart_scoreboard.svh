`ifndef UART_SCOREBOARD_SVH
`define UART_SCOREBOARD_SVH

class uart_scb extends uvm_scoreboard;
	`uvm_component_utils(uart_scb)

	uvm_analysis_imp_tx  #(uart_seq_item, uart_scb) imp_tx;
	uvm_analysis_imp_rx  #(uart_seq_item, uart_scb) imp_rx;
	uvm_analysis_imp_cmd #(uart_seq_item, uart_scb) imp_cmd;
	uvm_analysis_imp_drv #(uart_seq_item, uart_scb) imp_drv;

	byte_q_t    cmd_expect_data;       // rx bytes collected from "/"
	byte_q_t    cmd_prev_q;            // 종단 없이 끝난 이전 명령 (ERR_TERM_MISS) : 다음 "/" 에서 늦게 오는 error 대기

	logic [7:0] rx_data;
	int rx_write;

	int command_pass;                  // valid cmd   -> DUT handshake + matching cmd signal
	int command_error_pass;            // invalid cmd -> DUT error (correct error is also a pass)
	int command_fail;                  // neither of the above (real failure)
	int cmd_total;

	int hs_cnt [bit [5:0]];            // DUT output count : handshakes per cmd (key = same one-hot as CMD_GOLDEN)
	int err_cnt;                       // DUT output count : errors

	int total_cnt, pass_cnt, fail_cnt;
	int tx_write;
	int drv_write;

	// ---------------- loopback expected = what the driver actually sent (not mon_rx)
	//   mon_rx samples at nominal timing, so with baud error it can misread / mis-count frames.
	//   DUT tx always runs at nominal baud -> mon_tx is reliable.
	drv_frame_t drv_q[$];

	// ---------------- tolerance (baud error) result per error step
	//   index = baud_x10 / 5 -> 0 .. 20  (0.0 % .. 10.0 %, 0.5 % step)
	//   [0] = FASTER, [1] = SLOWER.  NOT counted in pass_cnt / fail_cnt (test PASS/FAIL)
	int  tol_pass [2][21];
	int  tol_fail [2][21];
	bit  tol_mode;                     // at least one baud-error frame was driven
	int  cmd_tol_skip;                 // decoder events skipped in tolerance mode

	function new(string name = "uart_scb", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("uart_scb", "[BUILD - SCOREBOARD]", UVM_LOW)
		imp_tx  = new("imp_tx",  this);
		imp_rx  = new("imp_rx",  this);
		imp_cmd = new("imp_cmd", this);
		imp_drv = new("imp_drv", this);

		foreach (CMD_GOLDEN[k]) hs_cnt[k] = 0;
	endfunction

	// one-hot key -> display name ("/get " -> "/get")
	function string cmd_label(bit [5:0] k);
		string s;
		if (!CMD_GOLDEN.exists(k)) return (k == '0) ? "none" : $sformatf("%06b", k);
		s = CMD_GOLDEN[k];
		return s.substr(0, s.len()-2);
	endfunction

	// judge on every decoder output (handshake / error)
	//   expected result comes only from the collected rx queue, not from DUT output
	virtual function void write_cmd(uart_seq_item t);
		bit [5:0] act_cmd;
		bit [5:0] exp_cmd   = '0;
		bit       valid     = 0;
		bit       ok;
		bit       from_prev = 0;       // 이번 출력이 이전 명령 (cmd_prev_q) 의 결과인지
		byte_q_t  q;

		act_cmd = {t.get, t.set, t.btn, t.mode, t.auto, t.off_set};

		if (t.handshake && CMD_GOLDEN.exists(act_cmd)) hs_cnt[act_cmd]++;
		if (t.error)                                   err_cnt++;

		// tolerance mode : bytes can be broken on purpose -> command judging is not meaningful
		if (tol_mode) begin
			cmd_tol_skip++;
			cmd_expect_data.delete();
			cmd_prev_q.delete();
			return;
		end
		cmd_total++;

		// 0. 판정 대상 고르기
		//    "/auto<sp>" 처럼 종단 없이 끝난 명령의 error 는 다음 명령의 "/" 를 받은 뒤에 옴
		//    -> 그 error 는 이전 명령 (cmd_prev_q) 으로 판정하고, 새 명령 큐 ("/") 는 그대로 둠
		if (cmd_prev_q.size() != 0 && t.error) begin
			q         = cmd_prev_q;
			from_prev = 1;
			cmd_prev_q.delete();
		end
		else q = cmd_expect_data;

		// 1. expected : search golden table for queue == "/" + cmd + " " + (CR | LF)
		if (q.size() >= 2 && q[$] inside {ASCII_CR, ASCII_LF})
			foreach (CMD_GOLDEN[k])
				if (q[0:$-1] == str2q(CMD_GOLDEN[k])) begin
					valid   = 1;
					exp_cmd = k;
				end

		// 2. compare with DUT output
		if (valid) ok = t.handshake && !t.error && (act_cmd == exp_cmd);
		else       ok = t.error && !t.handshake && (act_cmd == '0);

		if (ok && valid) begin
			command_pass++;
			`uvm_info("SCB_CMD", $sformatf("PASS       : rx = \"%s\" -> handshake + %s",
				q2str(q), cmd_label(act_cmd)), UVM_LOW)
		end
		else if (ok) begin
			command_error_pass++;
			`uvm_info("SCB_CMD", $sformatf("ERROR_PASS : rx = \"%s\" -> error", q2str(q)), UVM_LOW)
		end
		else begin
			command_fail++;
			`uvm_error("SCB_CMD", $sformatf("CMD FAIL : rx = \"%s\" | exp = %s | act = handshake %0b, error %0b, cmd %s",
				q2str(q),
				valid ? {"handshake + ", cmd_label(exp_cmd)} : "error",
				t.handshake, t.error, cmd_label(act_cmd)))
		end

		if (!from_prev) cmd_expect_data.delete();
	endfunction

	virtual function void write_rx(uart_seq_item t);
		rx_write++;

		// "/" 다음 바이트까지 error 가 안 왔으면 -> 종단 없는 명령에 DUT 가 error 를 안 낸 것
		if (cmd_prev_q.size() != 0) begin
			if (!tol_mode) begin
				cmd_total++;
				command_fail++;
				`uvm_error("SCB_CMD", $sformatf("CMD FAIL : rx = \"%s\" | exp = error | act = no output",
					q2str(cmd_prev_q)))
			end
			cmd_prev_q.delete();
		end

		if (t.rx_data == "/") begin
			// 종단 없이 끝난 명령 ("/" 로 시작, CR/LF 로 안 끝남) 은 결과가 늦게 오므로 보관
			if (cmd_expect_data.size() != 0 && cmd_expect_data[0] == "/" &&
			    !(cmd_expect_data[$] inside {ASCII_CR, ASCII_LF}))
				cmd_prev_q = cmd_expect_data;
			cmd_expect_data.delete();
		end
		cmd_expect_data.push_back(t.rx_data);

		rx_data = t.rx_data;
	endfunction

	function int tol_dir(kind_e k);
		return (k == FASTER) ? 0 : 1;
	endfunction

	virtual function void write_drv(uart_seq_item t);
		drv_frame_t f;
		f.data     = t.rx_data;
		f.kind     = t.kind;
		f.baud_x10 = t.baud_x10;
		drv_q.push_back(f);
		drv_write++;
		if (t.kind != NORMAL) tol_mode = 1;
	endfunction

	virtual function void write_tx(uart_seq_item t);
		drv_frame_t f;
		bit         ok;
		tx_write++;
		total_cnt++;

		if (drv_q.size() == 0) begin
			fail_cnt++;
			`uvm_error("SCB_LOOP", $sformatf("FAIL : unexpected tx = %02h (no driven frame)", t.tx_data))
			return;
		end

		f  = drv_q.pop_front();
		ok = (f.data == t.tx_data);

		if (f.kind == NORMAL) begin
			if (ok) begin
				pass_cnt++;
				`uvm_info("SCB_LOOP", $sformatf("PASS : exp = %02h , act = %02h", f.data, t.tx_data), UVM_MEDIUM)
			end
			else begin
				fail_cnt++;
				`uvm_error("SCB_LOOP", $sformatf("FAIL : exp = %02h , act = %02h", f.data, t.tx_data))
			end
		end
		else begin
			if (ok) tol_pass[tol_dir(f.kind)][f.baud_x10/5]++;
			else    tol_fail[tol_dir(f.kind)][f.baud_x10/5]++;
			`uvm_info("SCB_TOL", $sformatf("%-4s : %s %4.1f %% exp = %02h , act = %02h",
				ok ? "PASS" : "FAIL", f.kind.name(), f.baud_x10/10.0, f.data, t.tx_data), ok ? UVM_MEDIUM : UVM_LOW)
		end
	endfunction

	// frames driven but never echoed on tx
	function void check_phase(uvm_phase phase);
		int normal_missing = 0;
		super.check_phase(phase);
		foreach (drv_q[i]) begin
			if (drv_q[i].kind == NORMAL) normal_missing++;
			else tol_fail[tol_dir(drv_q[i].kind)][drv_q[i].baud_x10/5]++;
		end
		if (normal_missing != 0) begin
			fail_cnt += normal_missing;
			`uvm_error("SCB_LOOP", $sformatf("%0d normal byte(s) not received on tx", normal_missing))
		end
	endfunction

	// tolerance table + largest error (from 0 %) with no fail
	function string tol_report();
		string s, col[2], lim[2];
		int    max_ok[2], first_fail[2];
		s = "";
		for (int d = 0; d < 2; d++) begin
			max_ok[d]     = -1;
			first_fail[d] = -1;
			for (int i = 0; i <= 20; i++) begin
				if (tol_pass[d][i] + tol_fail[d][i] == 0) continue;
				if (tol_fail[d][i] != 0) begin first_fail[d] = i; break; end
				max_ok[d] = i;
			end
		end
		s = {s, " [TOLERANCE]  baud error vs loopback result (not in PASS/FAIL)\n"};
		s = {s, "    error  |   FASTER (pass/fail)  |   SLOWER (pass/fail)\n"};
		for (int i = 0; i <= 20; i++) begin
			if (tol_pass[0][i] + tol_fail[0][i] + tol_pass[1][i] + tol_fail[1][i] == 0) continue;
			for (int d = 0; d < 2; d++)
				col[d] = (tol_pass[d][i] + tol_fail[d][i] == 0) ? "        -          " :
				          $sformatf("%5d / %-5d %-6s", tol_pass[d][i], tol_fail[d][i], (tol_fail[d][i] == 0) ? "OK" : "FAIL");
			s = {s, $sformatf("   %5.1f %% |  %s  |  %s\n", i*0.5, col[0], col[1])};
		end
		for (int d = 0; d < 2; d++)
			lim[d] = (max_ok[d] < 0) ? "-" : $sformatf("%0.1f %%", max_ok[d]*0.5);
		s = {s, $sformatf("   no-fail up to : FASTER %s , SLOWER %s\n", lim[0], lim[1])};
		for (int d = 0; d < 2; d++)
			lim[d] = (first_fail[d] < 0) ? "-" : $sformatf("%0.1f %%", first_fail[d]*0.5);
		s = {s, $sformatf("   first fail at : FASTER %s , SLOWER %s\n", lim[0], lim[1])};
		s = {s, $sformatf("   decoder events not judged (tolerance mode) : %0d\n", cmd_tol_skip)};
		return s;
	endfunction

	function void report_phase(uvm_phase phase);
		string s;
		bit    loop_ok;
		bit    cmd_ok;

		super.report_phase(phase);

		loop_ok = (fail_cnt == 0);
		cmd_ok  = (command_fail == 0);

		s = "\n";
		s = {s, "==================================================\n"};
		s = {s, "                 UART SCOREBOARD\n"};
		s = {s, "==================================================\n"};
		s = {s, $sformatf(" [LOOPBACK]  driven  : %5d    tx byte : %5d    (mon_rx : %0d)\n", drv_write, tx_write, rx_write)};
		s = {s, $sformatf("             pass    : %5d    fail    : %5d   -> %s\n",
		                  pass_cnt, fail_cnt, loop_ok ? "PASS" : "FAIL")};
		s = {s, "--------------------------------------------------\n"};
		s = {s, $sformatf(" [COMMAND]   judged  : %5d\n", cmd_total)};
		s = {s, $sformatf("             command_pass       : %5d   (valid cmd   -> handshake)\n", command_pass)};
		s = {s, $sformatf("             command_error_pass : %5d   (invalid cmd -> error)\n",   command_error_pass)};
		s = {s, $sformatf("             command_fail       : %5d   -> %s\n",
		                  command_fail, cmd_ok ? "PASS" : "FAIL")};
		s = {s, "--------------------------------------------------\n"};
		s = {s, " [DUT OUTPUT]\n"};
		foreach (CMD_GOLDEN[k])
			s = {s, $sformatf("             %-7s : %5d\n", cmd_label(k), hs_cnt[k])};
		s = {s, $sformatf("             %-7s : %5d\n", "error", err_cnt)};
		if (tol_mode) begin
			s = {s, "--------------------------------------------------\n"};
			s = {s, tol_report()};
		end
		s = {s, "==================================================\n"};
		s = {s, $sformatf(" RESULT : %s\n", (loop_ok && cmd_ok) ? "*** TEST PASSED ***" : "*** TEST FAILED ***")};
		s = {s, "=================================================="};

		`uvm_info(get_type_name(), s, UVM_NONE)
	endfunction

endclass

`endif
