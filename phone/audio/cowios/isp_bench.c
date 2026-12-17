/* host benchmark + equality check for camera_isp.c's preview render (CowiOS) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "camera_isp.h"
extern int isp_fast;
static double now(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec*1e-9;}
static int md(const uint8_t*a,const uint8_t*b,size_t n){int m=0;for(size_t i=0;i<n;i++){int d=abs(a[i]-b[i]);if(d>m)m=d;}return m;}
int main(int argc,char**argv){
	int W=argc>4?atoi(argv[4]):2016,H=argc>5?atoi(argv[5]):1512, OW=argc>1?atoi(argv[1]):1504, OH=argc>2?atoi(argv[2]):1128, lsc=argc>3?atoi(argv[3]):0;
	struct redwood_camera_frame f; memset(&f,0,sizeof f);
	f.width=W; f.height=H; f.stride=W*5/4; f.bayer=0;
	uint8_t*raw=malloc((size_t)f.stride*H); srand(1); for(size_t i=0;i<(size_t)f.stride*H;i++) raw[i]=rand();
	static struct isp isp; isp_init(&isp);
	isp.wb[0]=1.9f; isp.wb[2]=1.6f; isp.digital=1.3f;
	float m[9]={1.6f,-0.4f,-0.2f,-0.3f,1.5f,-0.2f,0.0f,-0.5f,1.5f}; isp_set_ccm(&isp,m);
	if(lsc){isp.lsc.on=true; for(int c=0;c<3;c++)for(int y=0;y<LSC_H;y++)for(int x=0;x<LSC_W;x++) isp.lsc.gain[c][y][x]=1.0f+0.002f*((x*7+y*13+c*5)%300);}
	size_t ys=OW, n=(size_t)ys*OH;
	uint8_t *y0=malloc(n),*uv0=malloc(n/2+OW),*y1=malloc(n),*uv1=malloc(n/2+OW);
	for(int t=0;t<2;t++){ isp.turned=t;
	for(int v=0;v<2;v++){
		isp_fast=0; double a=now(); for(int k=0;k<5;k++) isp_render_nv12(&isp,&f,raw,y0,ys,uv0,ys,OW,OH,0,OH,v); double s=(now()-a)/5;
		isp_fast=1; a=now(); for(int k=0;k<5;k++) isp_render_nv12(&isp,&f,raw,y1,ys,uv1,ys,OW,OH,0,OH,v); double q=(now()-a)/5;
		printf("turned %d range %d: old %.1f ms new %.1f ms x%.2f  Y maxdiff %d UV maxdiff %d\n",t,v,s*1e3,q*1e3,s/q, md(y0,y1,n), md(uv0,uv1,(size_t)ys*(OH/2)));
	}}
	{struct isp_stats st; double a=now(); for(int k=0;k<5;k++) isp_measure(&isp,&f,raw,&st); printf("isp_measure %.1f ms\n",(now()-a)/5*1e3);}
	{double a=now(); for(int k=0;k<5;k++) memcpy(y0,raw,n<(size_t)f.stride*H?n:(size_t)f.stride*H); printf("memcpy %.1f ms\n",(now()-a)/5*1e3);}
	return 0;
}
