"""Build a signed square-root companded global relief map."""
import rasterio,numpy as np
from rasterio.enums import Resampling
with rasterio.open('/tmp/earth.tif') as f,open('Assets/relief.bin','wb') as out:
    for i in range(0,10800,200):
        a=f.read(1,window=((i,i+200),(0,21600)),out_shape=(100,10800),resampling=Resampling.bilinear)
        b=(128+np.sign(a)*np.ceil(np.sqrt(abs(a))*1.2)).clip(0,255).astype('uint8')
        out.write(b.tobytes())
