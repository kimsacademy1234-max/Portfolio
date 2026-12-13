// 타입별 경계값 테스트 (발표용)  -march=rv32i -O1
// 한 타입 구간에는 그 타입 명령만 연달아 나온다. 값 준비는 모두 구간 밖에서 미리 한다.
// 구간의 마지막 줄은 한 번 더 실행한다 : 결과가 레지스터·메모리에 저장된 모습까지 같은 타입 안에서 보려고.
#define HIDE(x) __asm__ volatile("" : "+r"(x))      // 컴파일러가 값을 미리 계산하지 못하게
#define KEEP(x) __asm__ volatile("" : : "r"(x))     // 안 쓰는 결과도 지우지 못하게
#define SYNC    __asm__ volatile("" : : : "memory") // 메모리 접근을 지우거나 옮기지 못하게
#define CODE(s) __attribute__((section(s), noipa, used))
#define REG(r)  __asm__(r)
#define AUIPC(p, imm) __asm__ volatile("auipc %0, " #imm : "=r"(p))   // C 로는 auipc 만 따로 만들 수 없음

#define MAX 0x7FFFFFFF                  // signed 최댓값
#define MIN ((int)0x80000000)           // signed 최솟값

void first(void); void next(void);
CODE(".rom_end")    void last(void)  { first(); }   // ROM 마지막 word 0x320
CODE(".text.first") void first(void) { next(); }    // ROM 앞쪽 0x008
CODE(".text.leaf")  void leaf(void)  { }            // 0x00C : ret 하나

CODE(".text.main") void main(void){
	register int max REG("a3") = MAX, min REG("a4") = MIN;
	register int one REG("a2") = 1,   n   REG("a1") = 31, zero REG("a0") = 0;
	register int r   REG("a5");
	register char *ram REG("s0") = 0;               // data memory 시작 주소
	register int w   REG("s4") = -1;                // 0xFFFFFFFF
	register int h   REG("s5") = 0x10000;
	register int b   REG("s6") = 0x100;
	HIDE(max); HIDE(min); HIDE(one); HIDE(n); HIDE(zero); HIDE(ram); HIDE(w); HIDE(h); HIDE(b);
	*(int *)(ram + 0x00) = 0xAAAAAAAA;  *(int *)(ram + 0xFC) = 0;      // 바뀐 byte 를 구분하려고
	*(int *)(ram + 0x10) = 0x8000807F;                                 // 7F 80 00 80
	SYNC;

	// R
	r = max + one;                       KEEP(r);
	r = min - one;                       KEEP(r);
	r = min >> n;                        KEEP(r);
	r = min < max;                       KEEP(r);
	r = (unsigned)min < (unsigned)max;   KEEP(r); HIDE(min);
	r = (unsigned)min < (unsigned)max;   KEEP(r);
	// I
	r = zero + 0x7FF;                    KEEP(r);
	r = zero - 0x800;                    KEEP(r);
	r = min >> 31;                       KEEP(r);
	r = (unsigned)min >> 31;             KEEP(r); HIDE(min);
	r = (unsigned)min >> 31;             KEEP(r);
	// S
	*(int   *)(ram + 0xFC) = w;          SYNC;
	*(short *)(ram + 0x02) = h;          SYNC;
	*(char  *)(ram + 0x00) = b;          SYNC;
	*(char  *)(ram + 0x00) = b;          SYNC;
	// IL
	r = *(signed char    *)(ram + 0x10); KEEP(r); SYNC;
	r = *(signed char    *)(ram + 0x11); KEEP(r); SYNC;
	r = *(unsigned char  *)(ram + 0x11); KEEP(r); SYNC;
	r = *(short          *)(ram + 0x12); KEEP(r); SYNC;
	r = *(unsigned short *)(ram + 0x12); KEEP(r); SYNC;
	r = *(int            *)(ram + 0xFC); KEEP(r); SYNC;
	r = *(int            *)(ram + 0xFC); KEEP(r); SYNC;
	// B
	if (min >= max)                     goto END;
	if ((unsigned)min >= (unsigned)max) goto C;
B:	if (zero == 0)                      goto END;
C:	if (w != 0)                         goto B;
END:
	// JAL
	last();                              SYNC;   // 여기로 돌아오지 않음
}

CODE(".text.next") void next(void){
	register void (*even)(void) REG("s1") = leaf;
	register void (*odd)(void)  REG("s2") = (void (*)(void))((char *)leaf + 1);
	register int r REG("a5");
	HIDE(even); HIDE(odd);
	// JALR
	even();
	odd();
	// LUI
	r = 0x00001000;  KEEP(r);
	r = 0x7FFFF000;  KEEP(r);
	r = 0x80000000;  KEEP(r);
	r = 0xFFFFF000;  HIDE(r);
	r = 0xFFFFF000;  KEEP(r);
	// AUIPC
	AUIPC(r, 0x00000);
	AUIPC(r, 0x7FFFF);
	AUIPC(r, 0x80000);
	AUIPC(r, 0xFFFFF);
	AUIPC(r, 0xFFFFF);

	while (1);
}
