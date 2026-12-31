"""Cuts the raw takes to the beat. Usage: cut.py <folder with takes>/ (run in the film project)"""
import subprocess,sys
R=sys.argv[1]
def cut(src,pieces,out):
    f=''.join(f"[0:v]trim=0:{a+d+0.2},fps=60,trim=start={a}:duration={d},setpts=PTS-STARTPTS[p{i}];" for i,(a,d) in enumerate(pieces))
    f+=''.join(f'[p{i}]' for i in range(len(pieces)))+f'concat=n={len(pieces)}:v=1,fps=30,format=yuv420p[v]'
    subprocess.run(['ffmpeg','-v','error','-y','-i',R+src,'-filter_complex',f,'-map','[v]','-c:v','libx264','-crf','14','-g','15','-preset','fast','-an',f'assets/{out}'],check=True)
cut('a-indigo.mp4',[(0.3,.492),(0.254,2.646),(4.30,.847),(6.10,2.969),(16.45,1.146),(17.79,.46),(19.43,.92),(21.057,.923),(22.987,.923),(24.927,1.604),(28.60,2.40)],'day.mp4')
cut('coach-indigo.mp4',[(0.0,1.5)],'coach.mp4')
cut('pillar-indigo.mp4',[(2.70,1.2),(5.40,.8)],'pillar.mp4')
