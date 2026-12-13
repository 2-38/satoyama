from pathlib import Path
import sys,json,math,hashlib
import numpy as np
from fetch import C,bounds,digest
def run(gamedir):
 info=json.loads(Path("coast-info.json").read_text())
 audit={}
 for key,(lat,lon) in C.items():
  path=Path(key+'.coast')
  m=info[key]
  assert digest(path)==m['sha256'] and path.stat().st_size==4*1152*864
  r=np.fromfile(path,dtype=[('z','<i2'),('wet','u1'),('class','u1')]).reshape(864,1152)
  assert np.all((r['wet']==255)==(r['z']==-1))
  assert np.all((r['wet']==255)==(r['class']==80))
  a=json.loads((gamedir/(key+'.json')).read_text())
  assert np.max(np.abs(np.array(a['bounds'])-bounds(lat,lon,16,8)))<1e-8
  base=np.array(a['heights']).reshape(144,288)
  part=r[396:468,504:648]
  ref=base.reshape(72,2,144,2)
  pred=(part['wet']/255)
  truth=(ref<0).mean(axis=(1,3))
  err=np.abs(truth-pred)
  inland=(truth==0)&(pred==0)
  ground=ref.mean(axis=(1,3))
  de=part['z'][inland]-ground[inland]
  best=max((round(float(np.corrcoef(truth.ravel(),np.flipud(pred).ravel())[0,1]),4),'inverted'),(round(float(np.corrcoef(truth.ravel(),pred.ravel())[0,1]),4),'normal'))
  audit[key]=dict(sharedCells=int(part.size),waterRef=float(truth.mean()),waterMean=float(pred.mean()),meanFractionError=float(err.mean()),thresholdAgreement=float(((truth>=.5)==(pred>=.5)).mean()),strongDisagree=int((err>.75).sum()),landN=int(inland.sum()),p50p95HeightAbsM=np.percentile(np.abs(de),[50,95]).tolist(),landCorr=float(np.corrcoef(ground[inland],part['z'][inland])[0,1]),best=best)
  print(key,audit[key])
 Path('coast-validation.json').write_text(json.dumps(audit,indent=2)+'\n')
if __name__=="__main__":run(Path(sys.argv[1]))
