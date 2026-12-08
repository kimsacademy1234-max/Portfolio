`ifndef UART_COVERAGE_SVH
`define UART_COVERAGE_SVH

// 모니터 3개 + 드라이버 1개 -> imp 4개 (uvm_subscriber 는 입력이 1개뿐이라 uvm_component 사용)
class uart_cov extends uvm_component;
	`uvm_component_utils(uart_cov)

	uvm_analysis_imp_tx  #(uart_seq_item, uart_cov) imp_tx;
	uvm_analysis_imp_rx  #(uart_seq_item, uart_cov) imp_rx;
	uvm_analysis_imp_cmd #(uart_seq_item, uart_cov) imp_cmd;
	uvm_analysis_imp_drv #(uart_seq_item, uart_cov) imp_drv;

	byte_q_t cmd_q;                    // "/" 부터 모은 rx 바이트 (scb 와 같은 규칙)
	byte_q_t cmd_prev_q;               // 종단 없이 끝난 이전 명령 (늦게 오는 error 대기)

	// ---------------- 0. 프레임 간격 (0 ~ 65)
	covergroup cg_interval with function sample(longint check_interval);
		option.per_instance = 1;
		cp_interval : coverpoint check_interval {
			bins interval [] = {[0:65]};
		}
	endgroup

	// ---------------- 1. 바이트 종류 (mon_rx / mon_tx)
	covergroup cg_byte with function sample(bit [7:0] b);
		option.per_instance = 1;
		cp_byte : coverpoint b {
			bins slash = {8'h2F};
			bins cr    = {8'h0D};
			bins lf    = {8'h0A};
			bins space = {8'h20};
			bins lower = {[8'h61:8'h7A]};
			bins upper = {[8'h41:8'h5A]};
			bins digit = {[8'h30:8'h39]};
			bins other = default;
		}
	endgroup

	// ---------------- 2. DUT 디코더 출력 (mon_cmd)
	covergroup cg_out with function sample(bit hs, bit err, bit [5:0] out);
		option.per_instance = 1;
		cp_hs_cmd : coverpoint out iff (hs) {
			bins get  = {6'b100000};
			bins set  = {6'b010000};
			bins btn  = {6'b001000};
			bins mode = {6'b000100};
			bins auto = {6'b000010};
			bins off  = {6'b000001};
		}
		cp_err : coverpoint err { bins error = {1}; }
	endgroup

	// ---------------- 3. 명령 단위 (rx 큐 파싱 + DUT 결과)
	covergroup cg_cmd with function sample(bit valid, bit hs, bit [5:0] exp_cmd, int sp_cnt, bit [7:0] last);
		option.per_instance = 1;

		cp_valid  : coverpoint valid { bins valid = {1}; bins invalid = {0}; }
		cp_result : coverpoint hs    { bins handshake = {1}; bins error = {0}; }

		x_valid_result : cross cp_valid, cp_result {
			ignore_bins dut_bug = (binsof(cp_valid.valid)   && binsof(cp_result.error)) ||
			                      (binsof(cp_valid.invalid) && binsof(cp_result.handshake));
		}

		cp_cmd : coverpoint exp_cmd iff (valid) {
			bins get  = {6'b100000};
			bins set  = {6'b010000};
			bins btn  = {6'b001000};
			bins mode = {6'b000100};
			bins auto = {6'b000010};
			bins off  = {6'b000001};
		}

		cp_space : coverpoint sp_cnt {
			bins none     = {0};
			bins one      = {1};
			bins two_plus = {[2:$]};
		}

		cp_term : coverpoint last {
			bins cr    = {ASCII_CR};
			bins lf    = {ASCII_LF};
			bins other = default;
		}

		x_cmd_term : cross cp_cmd, cp_term;
	endgroup

	// ---------------- 4. 오류 종류 (rx 바이트 관측 기반 분류, classify_cmd) x DUT 결과
	covergroup cg_err with function sample(err_e kind, bit [1:0] res);
		option.per_instance = 1;
		cp_kind : coverpoint kind;
		cp_res  : coverpoint res { bins none = {0}; bins handshake = {1}; bins error = {2}; }
		x_kind_res : cross cp_kind, cp_res {
			ignore_bins garbage     = binsof(cp_kind) intersect {ERR_GARBAGE};
			ignore_bins none_bad    = binsof(cp_kind) intersect {ERR_NONE}     && !binsof(cp_res.handshake);
			ignore_bins noslash_bad = binsof(cp_kind) intersect {ERR_NO_SLASH} && !binsof(cp_res.none);
			ignore_bins err_bad     = binsof(cp_kind) intersect {[ERR_CHAR_MISS:ERR_TERM_MISS]} && !binsof(cp_res.error);
		}
	endgroup

	// ---------------- 5. 보드레이트 오차 (driver 가 보낸 프레임)
	//   방향 2 (FASTER / SLOWER) x 오차 21 단계 (0.0 ~ 10.0 %, 0.5 %) = 42 bins
	covergroup cg_baud with function sample(kind_e k, int unsigned x10);
		option.per_instance = 1;
		cp_dir : coverpoint k   { bins faster = {FASTER}; bins slower = {SLOWER}; }
		cp_err : coverpoint x10 { bins pct[] = {0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85, 90, 95, 100}; }
		x_dir_err : cross cp_dir, cp_err;
	endgroup

	// cg_err 용 수집 상태
	byte_q_t  err_cur_q;
	bit       err_collecting;
	bit [1:0] err_cur_res;
	byte_q_t  err_idle_q;
	bit [1:0] err_idle_res;
	byte_q_t  err_pend_q;
	bit [1:0] err_pend_res;
	bit       err_pend_valid;
	int       err_kind_cnt [err_e];

	function new(string name = "uart_cov", uvm_component parent);
		super.new(name, parent);
		cg_byte     = new();
		cg_out      = new();
		cg_cmd      = new();
		cg_interval = new();
		cg_err      = new();
		cg_baud     = new();
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("uart_cov", "[BUILD - COVERAGE]", UVM_LOW)
		imp_tx  = new("imp_tx",  this);
		imp_rx  = new("imp_rx",  this);
		imp_cmd = new("imp_cmd", this);
		imp_drv = new("imp_drv", this);
	endfunction

	virtual function void write_drv(uart_seq_item t);
		if (t.kind != NORMAL) cg_baud.sample(t.kind, t.baud_x10);
	endfunction

	function void err_finish_pend();
		err_e kind;
		if (!err_pend_valid) return;
		kind = classify_cmd(err_pend_q);
		cg_err.sample(kind, err_pend_res);
		if (err_kind_cnt.exists(kind)) err_kind_cnt[kind]++;
		else                           err_kind_cnt[kind] = 1;
		`uvm_info("COV_ERR", $sformatf("%-15s rx = \"%s\" -> %s", kind.name(), q2str(err_pend_q),
			(err_pend_res == 1) ? "handshake" : (err_pend_res == 2) ? "error" : "none"), UVM_MEDIUM)
		err_pend_valid = 0;
		err_pend_q.delete();
	endfunction

	function void err_to_pend(byte_q_t q, bit [1:0] res);
		err_pend_q     = q;
		err_pend_res   = res;
		err_pend_valid = 1;
	endfunction

	function void err_rx(bit [7:0] b);
		err_finish_pend();

		if (b == "/") begin
			if (err_collecting)            err_to_pend(err_cur_q,  err_cur_res);
			else if (err_idle_q.size())    err_to_pend(err_idle_q, err_idle_res);
			err_cur_q.delete();
			err_cur_q.push_back(b);
			err_cur_res    = 0;
			err_collecting = 1;
			err_idle_q.delete();
			err_idle_res   = 0;
		end
		else if (err_collecting) begin
			err_cur_q.push_back(b);
			if (b inside {ASCII_CR, ASCII_LF}) begin
				err_to_pend(err_cur_q, err_cur_res);
				err_cur_q.delete();
				err_collecting = 0;
			end
		end
		else begin
			if (b inside {ASCII_CR, ASCII_LF}) begin
				if (err_idle_q.size()) begin
					err_idle_q.push_back(b);
					err_to_pend(err_idle_q, err_idle_res);
				end
				err_idle_q.delete();
				err_idle_res = 0;
			end
			else err_idle_q.push_back(b);
		end
	endfunction

	function void err_out(bit hs);
		bit [1:0] r = hs ? 2'd1 : 2'd2;
		if (err_pend_valid && err_pend_res == 0) err_pend_res = r;
		else if (err_collecting)                 err_cur_res  = r;
		else                                     err_idle_res = r;
	endfunction

	virtual function void write_rx(uart_seq_item t);
		cg_byte.sample(t.rx_data);
		if (t.check_interval >= 0) cg_interval.sample(t.check_interval);
		cmd_prev_q.delete();
		if (t.rx_data == "/") begin
			if (cmd_q.size() != 0 && cmd_q[0] == "/" && !(cmd_q[$] inside {ASCII_CR, ASCII_LF}))
				cmd_prev_q = cmd_q;
			cmd_q.delete();
		end
		cmd_q.push_back(t.rx_data);
		err_rx(t.rx_data);
	endfunction

	virtual function void write_tx(uart_seq_item t);
		cg_byte.sample(t.tx_data);
	endfunction

	virtual function void write_cmd(uart_seq_item t);
		bit [5:0] out;
		bit [5:0] exp_cmd   = '0;
		bit       valid     = 0;
		int       sp_cnt    = 0;
		bit [7:0] last      = '0;
		bit       from_prev = 0;
		byte_q_t  q;

		out = {t.get, t.set, t.btn, t.mode, t.auto, t.off_set};
		cg_out.sample(t.handshake, t.error, out);
		err_out(t.handshake);

		if (cmd_prev_q.size() != 0 && t.error) begin
			q         = cmd_prev_q;
			from_prev = 1;
			cmd_prev_q.delete();
		end
		else q = cmd_q;

		if (q.size() != 0) begin
			last = q[$];
			foreach (q[i]) if (q[i] == " ") sp_cnt++;

			if (q.size() >= 2 && last inside {ASCII_CR, ASCII_LF})
				foreach (CMD_GOLDEN[k])
					if (q[0:$-1] == str2q(CMD_GOLDEN[k])) begin
						valid   = 1;
						exp_cmd = k;
					end
		end

		cg_cmd.sample(valid, t.handshake, exp_cmd, sp_cnt, last);
		if (!from_prev) cmd_q.delete();
	endfunction

	function void extract_phase(uvm_phase phase);
		super.extract_phase(phase);
		err_finish_pend();
		if (err_collecting && err_cur_q.size()) begin
			err_to_pend(err_cur_q, err_cur_res);
			err_finish_pend();
		end
		else if (err_idle_q.size()) begin
			err_to_pend(err_idle_q, err_idle_res);
			err_finish_pend();
		end
	endfunction

	function void report_phase(uvm_phase phase);
		string s;
		err_e  e;
		super.report_phase(phase);
		s = "\n";
		s = {s, "==================================================\n"};
		s = {s, "                 UART COVERAGE\n"};
		s = {s, "==================================================\n"};
		s = {s, $sformatf(" cg_interval (rx frame gap 0~65) : %6.2f %%\n", cg_interval.get_inst_coverage())};
		s = {s, $sformatf(" cg_byte  (rx/tx byte kind)      : %6.2f %%\n", cg_byte.get_inst_coverage())};
		s = {s, $sformatf(" cg_out   (DUT handshake/error)  : %6.2f %%\n", cg_out.get_inst_coverage())};
		s = {s, $sformatf(" cg_cmd   (command level)        : %6.2f %%\n", cg_cmd.get_inst_coverage())};
		s = {s, $sformatf("   x_valid_result                : %6.2f %%\n", cg_cmd.x_valid_result.get_inst_coverage())};
		s = {s, $sformatf("   x_cmd_term                    : %6.2f %%\n", cg_cmd.x_cmd_term.get_inst_coverage())};
		s = {s, $sformatf(" cg_baud  (baud error dir x 0.5%%): %6.2f %%\n", cg_baud.get_inst_coverage())};
		s = {s, $sformatf(" cg_err   (error kind x result)  : %6.2f %%\n", cg_err.get_inst_coverage())};
		s = {s, $sformatf("   cp_kind                       : %6.2f %%\n", cg_err.cp_kind.get_inst_coverage())};
		s = {s, $sformatf("   x_kind_res                    : %6.2f %%\n", cg_err.x_kind_res.get_inst_coverage())};
		s = {s, "--------------------------------------------------\n"};
		s = {s, " [ERROR KIND observed on rx]\n"};
		e = e.first();
		forever begin
			s = {s, $sformatf("   %-17s : %5d\n", e.name(), err_kind_cnt.exists(e) ? err_kind_cnt[e] : 0)};
			if (e == e.last()) break;
			e = e.next();
		end
		s = {s, "=================================================="};
		`uvm_info(get_type_name(), s, UVM_NONE)
	endfunction

endclass

`endif
