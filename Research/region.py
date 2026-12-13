import rasterio as rio, numpy as np, json, math
from rasterio.windows import from_bounds
from rasterio.enums import Resampling
def region(name,lat,lon,width):
    tag='N%02d_00_E%03d_00'%(lat,lon)
    dem='https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_'+tag+'_DEM/Copernicus_DSM_COG_10_'+tag+'_DEM.tif'
    cover='https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_N%02dE%03d_Map.tif'%(int(lat)//3*3,int(lon)//3*3)
    dx=width/(222*math.cos(math.radians(lat)))
    dy=width/444
    bounds=(lon-dx,lat-dy,lon+dx,lat+dy)
    def get(url,mode):
        print(url,flush=True)
        with rio.open(url) as src:
            return src.read(1,window=from_bounds(*bounds,transform=src.transform),out_shape=(144,288),resampling=mode)
    water=get(cover,Resampling.nearest)==80
    height=get(dem,Resampling.bilinear)
    data=np.where(water,-1,np.maximum(height,0)).round().astype(int)
    print(name,water.mean(),height.max())
    json.dump(dict(lat=lat,lon=lon,width=width,bounds=bounds,heights=data.flatten().tolist()),open('Assets/'+name+'.json','w'))
if __name__=='__main__':
    region('hiroshima',34.261,132.409,16)
    region('hakodate',41.775,140.681,16)
