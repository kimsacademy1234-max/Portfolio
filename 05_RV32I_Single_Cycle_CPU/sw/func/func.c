


















			 //call by pointer // call by value
int bubble_sort(int*arr,int num);
void swap(int *a, int *b); 


void main(void){
	int data[6] = {5,3,1,2,4};    // 각 요소당 4byte
	int lui  	= 0;
							      //  c  언어에서 앞에 생략되면 기본적으로 자료형이 signed 이다 
	
	bubble_sort(data,5); //data 배열의 주소값을 전달함. 몇개있는지 모르기 때문에
						//size  도 알려줘야 한다
						// 배열일 경우 이름이 곧 주소가 된다.
	lui = 0x12345678;
	while(1); //항상 참 pc값이 계속 이 자리에서 멈춰있음	


	}

int bubble_sort(int*arr,int num){


	for(int j=0; j<num-1; j++){

		for(int i=0; i<(num-1-j); i++){

			if(arr[i] < arr[i+1]){
				swap(&arr[i],&arr[i+1]);  //
			}

		}
	}

	return 0;
}

// * -> call by pointer -> 주소에 있는 value를 관찰하고 값을 바꿔 넣는다. 

void swap(int *a, int *b){
	int temp; // 주소를 받는 변수
	temp = *a;  // temp에 a 주소의 value를 저장 
	*a 	 = *b;	// a 주소에는 b  value 저장
	*b 	 = temp; 
}









