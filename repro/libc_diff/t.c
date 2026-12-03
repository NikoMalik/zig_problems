#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <errno.h>
#include <stdint.h>
#include <ctype.h>
#include <wchar.h>
static uint64_t s=88172645463325252ull;
static uint64_t xr(void){s^=s<<13;s^=s>>7;s^=s<<17;return s;}
static double rd(void){uint64_t b;do{b=xr();}while(0);double d;memcpy(&d,&b,8);return d;}
int main(void){
  for(int i=0;i<2000000;i++){double a=rd(),b=rd();double h=hypot(a,b);uint64_t u;memcpy(&u,&h,8);printf("H %016llx\n",(unsigned long long)u);if(i>200000)break;}
  const char*ns[]={"2.2250738585072011e-308","4.9e-324","1e-400","1.7976931348623157e308","1e309","0x1.8p1","nan","inf","-0","  +12.5e3xyz","1e","0x","2.47032822920623272e-324","9007199254740993","123456789012345678901234567890e-20",".e1","1.e2", "0x1p-1074","0x1.fffffffffffff8p1023",NULL};
  for(int i=0;ns[i];i++){errno=0;char*e;double d=strtod(ns[i],&e);printf("D %s -> %a end=%ld errno=%d\n",ns[i],d,(long)(e-ns[i]),errno);}
  const char*is[]={"9223372036854775808","-9223372036854775809","0x7fffffffffffffff","  -0x10","0x","08","+-1","99999999999999999999999",NULL};
  for(int i=0;is[i];i++){for(int base=0;base<=16;base+=8){errno=0;char*e;long v=strtol(is[i],&e,base);printf("L %s b%d -> %ld end=%ld errno=%d\n",is[i],base,v,(long)(e-is[i]),errno);}
   errno=0;char*e;unsigned long uv=strtoul(is[i],&e,0);printf("U %s -> %lu end=%ld errno=%d\n",is[i],uv,(long)(e-is[i]),errno);}
  for(int c=-1;c<256;c++)printf("C %d %d%d%d%d %d %d\n",c,!!isalpha(c),!!isdigit(c),!!isspace(c),!!isprint(c),tolower(c),toupper(c));
  errno=0;void*p=calloc((size_t)1<<40,(size_t)1<<40);printf("calloc ovf %p errno=%d\n",p,errno);
  errno=0;p=malloc((size_t)-1);printf("malloc huge %p errno=%d\n",p,errno);
  p=realloc(NULL,0);printf("realloc0 %s\n",p?"ptr":"null");
  printf("strverscmp %d %d\n",strverscmp("a01","a1")<0,strverscmp("000","00")<0);
  printf("atoi %d %d\n",atoi(" 2147483647"),atoi("-12x"));
  printf("strncmp %d\n",strncmp("ab\xff","ab\x01",3)>0);
  printf("memcmp %d\n",memcmp("\x80","\x01",1)>0);
  printf("strcasecmp %d\n",strcasecmp("\xc0","\xe0"));
  printf("lround %ld %ld %ld\n",lround(2.5),lround(-2.5),lround(1e300));
  printf("cbrt %a %a\n",cbrt(-27.0),cbrt(0x1p-1074));
  printf("log1p %a %a\n",log1p(-1.0),log1p(-0x1p-60));
  printf("tanh %a\n",tanh(0x1p-30));
  wchar_t w[]=L"abc";printf("wcslen %zu\n",wcslen(w));
  return 0;}
