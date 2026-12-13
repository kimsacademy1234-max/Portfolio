	.section .text.start
	.globl _start
_start:
	li   sp, 0xF0         # 맨 끝 word(0xFC)는 경계값 테스트용으로 비워 둠
	j    main
