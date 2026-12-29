 // RAM : base address 0x1000_0000
 // GPI : base address 0x2000_1000
// GPIO : base address 0x2000_2000
 // FND : base address 0x2000_3000
// UART : base address 0x2000_4000





// SYSTEM DEFINE
#define __IO        volatile
#define SYS_ERROR   (-1)
#define SYS_OK      (1)
#define CTR_INIT_VALUE (0xf0u)


typedef struct {
    __IO unsigned int DDR;  // offset address 00
    __IO unsigned int ODR;  // offset address 04
} GPO_typedef;
typedef struct {
    __IO unsigned int DDR;
    __IO unsigned int IDR;
} GPI_typedef;

typedef struct {
    __IO unsigned int DDR;  // offset address 00  (1 : 출력, 0 : 입력)
    __IO unsigned int ODR;  // offset address 04
    __IO unsigned int IDR;  // offset address 08
} GPIO_typedef;




typedef struct {
    __IO unsigned int  DDR_UART;        // offset address 00
    __IO unsigned int  DDR_UART_STATUS; // offset address 04
    __IO unsigned int  CTR;             // offset address 08   -- gpi regiseter
    __IO unsigned int  IDR;             // offset address 0C
    __IO unsigned int  DDR_SW;          // offset address 10   

} FND_typedef;


typedef struct {
    __IO unsigned int STS;  // [tx empty] : bit 0, [tx full] : bit 1, [rx empty] : bit 2,[rx full] : bit 3 
    __IO unsigned int TXD;  // 1byte : offset address 04
    __IO unsigned int RXD;  // 1byte : offset address 08
} UART_typedef;

#define GPO_BASE    (0x20000000u)
#define GPI_BASE    (0x20001000u)
#define GPIO_BASE   (0x20002000u)   // hex : 0x20002000, u:unsigned
#define FND_BASE    (0x20003000u)
#define UART_BASE   (0x20004000u)

#define GPOA        (GPO_typedef *)     GPO_BASE
#define GPIB        (GPI_typedef *)     GPI_BASE
#define GPIOC       (GPIO_typedef *)    GPIO_BASE 
#define FND         (FND_typedef *)     FND_BASE
#define UART0       (UART_typedef *)    UART_BASE

// bit field 
#define BIT0        (1u)
#define BIT1        (1u<<1)
#define BIT2        (1u<<2)
#define BIT3        (1u<<3)
#define BIT4        (1u<<4)
#define BIT5        (1u<<5)
#define BIT6        (1u<<6)
#define BIT7        (1u<<7)

// uart bit field
#define TX_EMPTY    (1u)
#define TX_FULL     (1u<<1)
#define RX_EMPTY    (1u<<2)
#define RX_FULL     (1u<<3)

// APP Define
#define LED_BLINK       (1)
#define FND_DISPLAY     (2)
#define UART_LOOPBACK   (3)

#define GPI_UART_ENABLE (1u)





// HAL
int           GPO_init(GPO_typedef *gpo, unsigned int control);
void          GPO_write(GPO_typedef *gpo, unsigned int wdata);
void          GPI_init(GPI_typedef *gpi, unsigned int control);
unsigned int  GPI_read(GPI_typedef *gpi);
void          UART_putc(UART_typedef *uart, unsigned char c);
unsigned char UART_getc(UART_typedef *uart);
unsigned int  UART_status(UART_typedef *uart);

int           FND_init();
unsigned int  FND_uart_status_read(FND_typedef *fnd);
unsigned int  FND_uart_ddr_read(FND_typedef *fnd);
unsigned int  FND_ctr_read(FND_typedef *fnd);

void FND_ctr_write(FND_typedef *fnd, unsigned int control);
void FND_ddr_write(FND_typedef *fnd, unsigned int wdata);
void FND_uart_status_write(FND_typedef *fnd, unsigned int wdata);
void FND_sw_write(FND_typedef *fnd, unsigned int wdata);
unsigned int FND_idr_read(FND_typedef *fnd);

void UART_put2(UART_typedef *uart, unsigned short data);
void UART_put_dec2(UART_typedef *uart, unsigned int value);
void UART_put4(UART_typedef *uart, unsigned int data);

// system
int  sys_init(void);
void delay(int ms);
// application
void app_led_blink  (unsigned int blink_time);
void app_uart_loopback(void);
//void app_sys_error_display(void);

void app_uart_fnd(void);
void app_push_display(unsigned int string);
unsigned int app_ASCII_SENDER(unsigned int data);
unsigned char app_ASCII_Decoder(unsigned char dec_in);





int main(void) {
    int ret = SYS_ERROR;
    int tick_count = 0; // 1sec tick count
    unsigned int app_sel = LED_BLINK;

    // system init
    ret = sys_init();
    if (ret != SYS_OK) {
        return SYS_ERROR;
    }
    // GPO test
    // gpo ddr : 0xa5 write
    delay(1000);
    GPO_write(GPOA, 0x00);
	
    while(1){
        app_uart_fnd();
    };   // loop

    return 0;
}



void delay(int ms) {
    // no op, 100Mhz, CPI = 4
    int temp = 0;
    for (volatile int i = 0; i< ms*3030 ; i++) {
            temp++;
    }
}
/////////////////////////////////////////////////
// application layer
/////////////////////////////////////////////////
// blink_time : msec
void app_led_blink(unsigned int blink_time){
        // to read from sw [7:0]
        unsigned int read_sw = 0;
        
        read_sw = GPI_read(GPIB);
        // to write from led [7:0]
        GPO_write(GPOA,read_sw);
        delay(blink_time);
        GPO_write(GPOA,0x00);
        delay(blink_time);

}
// uart loop back
void app_uart_loopback(void){
    unsigned char read_uart;
    read_uart = UART_getc(UART0);
    UART_putc(UART0,read_uart);
}


//void app_sys_error_display(FND_typedef *fnd,UART_typedef *uart){
//}


void app_uart_fnd(void){
		unsigned int show_push = 1; 
		unsigned int prev_sec  = 0xFF;                       // 처음 한 번은 무조건 전송
	
		while(1){
			unsigned int gpi = (GPI_read(GPIB) & 0xF7);
			if(gpi & GPI_UART_ENABLE){
					unsigned int sts;
					if(show_push){
						 app_push_display('push');
						 show_push = 0;
						 delay(500);                               // push 보여주는 시간

						 sts = UART_status(UART0);
						 FND_ctr_write(FND,gpi);                   // UART 화면으로 전환
						 FND_uart_status_write(FND,sts);
						 if(sts & RX_EMPTY) FND_ddr_write(FND,0);  // EMPTY=1 에서 0x00 에 쓰면 empt 표시 (2초)
					}

					FND_ctr_write(FND,gpi);
					sts = UART_status(UART0);

					if(!(sts & RX_EMPTY)){
						FND_ctr_write(FND,gpi);
						FND_uart_status_write(FND,sts);
						FND_ddr_write(FND,UART_getc(UART0));
						UART_put4(UART0,FND_idr_read(FND));
						UART_put2(UART0,'\r\n');

					}
			}
			else{
					unsigned int watch_idr;
					unsigned int sec;

					FND_ctr_write(FND,gpi);                   // UART_SEL=0 : IDR 을 시계값으로 전환
					watch_idr = FND_idr_read(FND);            // {hour,min,sec,msec}
					sec       = (watch_idr >> 8) & 0xFF;

					if(sec != prev_sec){                      // 초가 바뀔 때만 HH:MM:SS 전송
						prev_sec = sec;
						UART_put_dec2(UART0, (watch_idr >> 24) & 0xFF);
						UART_putc    (UART0, ':');
						UART_put_dec2(UART0, (watch_idr >> 16) & 0xFF);
						UART_putc    (UART0, ':');
						UART_put_dec2(UART0, sec);
						UART_put2    (UART0, '\r\n');
					}

					show_push = 1; 
			}
		}
}









void app_push_display(unsigned int string){
		
		FND_ctr_write(FND,0xFC); // CTR[3] on : free fnd drive
		// push display for uart
		FND_sw_write(FND,app_ASCII_SENDER(string));
		UART_put4(UART0,string);
		UART_put2(UART0,'\r\n');
}




unsigned int app_ASCII_SENDER(unsigned int data){
		unsigned int font = 0xFFFFFFFF;
		font =   (app_ASCII_Decoder(data >> 24 ) << 24)
				|(app_ASCII_Decoder(data >> 16) << 16)
				|(app_ASCII_Decoder(data >> 8 ) << 8) 
				|(app_ASCII_Decoder(data)); 
		
		return font;
}



unsigned char app_ASCII_Decoder(unsigned char dec_in){

	
		if(dec_in == '0')		  		   return      0xC0;
		if(dec_in == '1')		  		   return      0xF9;
		if(dec_in == '2')		  		   return      0xA4;
		if(dec_in == '3')		  		   return      0xB0;
		if(dec_in == '4')		  		   return      0x99;
		if(dec_in == '5')		  		   return      0x92;
		if(dec_in == '6')		  		   return      0x82;
		if(dec_in == '7')		  		   return      0xF8;
		if(dec_in == '8')		  		   return      0x80;
		if(dec_in == '9')		  		   return      0x90;
		if(dec_in == 'A' || dec_in == 'a') return	   0x88;
		if(dec_in == 'B' || dec_in == 'b') return	   0x83;
		if(dec_in == 'C' || dec_in == 'c') return	   0xC6;
		if(dec_in == 'D' || dec_in == 'd') return	   0xA1;
		if(dec_in == 'E' || dec_in == 'e') return	   0x86;
		if(dec_in == 'F' || dec_in == 'f') return	   0x8E;
		if(dec_in == 'G' || dec_in == 'g') return	   0xC2;
		if(dec_in == 'H' || dec_in == 'h') return	   0x89;
		if(dec_in == 'I' || dec_in == 'i') return	   0xCF;
		if(dec_in == 'J' || dec_in == 'j') return	   0xE1;
		if(dec_in == 'L' || dec_in == 'l') return	   0xC7;
		if(dec_in == 'N' || dec_in == 'n') return	   0xAB;
		if(dec_in == 'O' || dec_in == 'o') return	   0xA3;
		if(dec_in == 'P' || dec_in == 'p') return	   0x8C;
		if(dec_in == 'Q' || dec_in == 'q') return	   0x98;
		if(dec_in == 'R' || dec_in == 'r') return	   0xAF;
		if(dec_in == 'S' || dec_in == 's') return	   0x92;
		if(dec_in == 'T' || dec_in == 't') return	   0x87;
		if(dec_in == 'U' || dec_in == 'u') return	   0xC1;
		if(dec_in == 'Y' || dec_in == 'y') return	   0x91;
		if(dec_in == 'Z' || dec_in == 'z') return	   0xA4;
		if(dec_in == '-')   			   return      0xBF;
		if(dec_in == '_')   			   return      0xF7;
		if(dec_in == '=')   			   return      0xB7;
		if(dec_in == '.')   			   return      0x7F;
		if(dec_in == '?')   			   return      0xAC;
		return 0xF7;
}



/////////////////////////////////////////////////
// hardware abstract layer
/////////////////////////////////////////////////
// IO, periphral system init function
int sys_init(void) {
    int ret = SYS_ERROR;
    ret = GPO_init(GPOA, 0xff);
    if(!ret) return ret;
    GPI_init(GPIB, 0xff);
   	
	ret = FND_init();
	if(!ret) return ret;

	return ret;
}

// GPO_init
int GPO_init(GPO_typedef *gpo, unsigned int control) {
    int ret = SYS_ERROR;
    ret = gpo->DDR;
    if (ret != 0x00) 
        return SYS_ERROR;
    gpo->DDR = control;
    return SYS_OK;
}
// GPI port init
void GPI_init(GPI_typedef *gpi, unsigned int control) {
    gpi->DDR = control;
}
// GPO write
void GPO_write(GPO_typedef *gpo, unsigned int wdata) {
    gpo->ODR = wdata;
}
// GPI read
unsigned int GPI_read(GPI_typedef *gpi){
    return gpi->IDR;
}

//---------------------------FND----------------------------------//
// FND
int FND_init(void){
   		int ret = SYS_ERROR;
		ret = FND_ctr_read(FND);
		if(ret!=0x00) return SYS_ERROR;
		ret = FND_uart_status_read(FND);
		if(ret!=0x00) return SYS_ERROR;
		ret = FND_uart_ddr_read(FND);
		if(ret!=0x00) return SYS_ERROR;
		return SYS_OK;
}


// fnd : read operation
unsigned int FND_uart_status_read(FND_typedef *fnd){
	return fnd->DDR_UART_STATUS;
}
unsigned int FND_uart_ddr_read(FND_typedef *fnd){
	return fnd->DDR_UART;
}
unsigned int FND_ctr_read(FND_typedef *fnd){
	return fnd->CTR; 
}

unsigned int FND_idr_read(FND_typedef *fnd){
	return fnd->IDR;
}

// fnd : write operation 

void FND_ctr_write(FND_typedef *fnd, unsigned int control){
	fnd->CTR = control;
}
void FND_ddr_write(FND_typedef *fnd, unsigned int wdata) {
    fnd->DDR_UART= wdata;
}

void FND_uart_status_write(FND_typedef *fnd, unsigned int wdata){
	fnd->DDR_UART_STATUS = wdata;
}


void FND_sw_write(FND_typedef *fnd, unsigned int wdata){
	fnd->DDR_SW = wdata;
}




//--------------------------uart ---------------------------------//

void UART_putc(UART_typedef *uart, unsigned char c) {
    // check tx_full
    while((uart->STS&TX_FULL)); // if tx_fifo full then to wait
    uart->TXD = (unsigned int)c;
}

void UART_put2(UART_typedef *uart, unsigned short data){
	for(int i = 8; i>=0; i -=8)
		UART_putc(uart,(unsigned char)(data >> i));
}

void UART_put4(UART_typedef *uart, unsigned int data){
	for(int i = 24; i>=0; i -=8)
		UART_putc(uart,(unsigned char)(data >> i));
}


unsigned char UART_getc(UART_typedef *uart) {
    while((uart->STS&RX_EMPTY)); // if rx_fifo empty then to wait
    return (unsigned char) uart->RXD;
}

unsigned int UART_status(UART_typedef *uart){
	return uart->STS;
}


void UART_put_dec2(UART_typedef *uart, unsigned int value){
		unsigned int tens = 0;
		while(value >= 10){
			
			value -= 10;
			tens++;

		}
		UART_putc(uart, (unsigned char)('0' + tens));
		UART_putc(uart, (unsigned char)('0' + value));

}






