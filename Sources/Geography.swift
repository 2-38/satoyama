import Foundation
import simd
struct Globe {
    var lat:Double=34.261,lon:Double=132.409,width:Double=16
    var zoom:Double=1,seed:UInt64=81
    static func wrap(_ x:Double)->Double {x-360*floor((x+180)/360)}
    mutating func center(_ y:Double,_ x:Double){
        lat=min(90,max(-90,y));lon=Self.wrap(x)
    }
    func coordinate(_ u:Double,_ v:Double)->(Double,Double)? {
        let x=u/zoom,y=v/zoom
        guard x*x+y*y<1 else { return nil }
        let z=sqrt(1-x*x-y*y), a=lat*Double.pi/180
        let latitude=asin(max(-1,min(1,sin(a)*z+cos(a)*y)))
        let longitude=lon+atan2(x,z*cos(a)-y*sin(a))*180/Double.pi
        return (latitude*180/Double.pi,Self.wrap(longitude))
    }
    var preset:Region? {
        guard abs(width-16)<0.0001 else {return nil}
        if abs(lat-34.261)+abs(lon-132.409)<0.00001 {return .japan(false)}
        if abs(lat-41.775)+abs(lon-140.681)<0.00001 {return .japan(true)}
        return nil
    }
    func terrain(_ relief:Data)->Region {
        if let preset { return preset }
        var h=[Int]()
        for j in 0..<144 {
            for k in 0..<288 {
                let a=(Double(k)+0.5-144)*width/(288*6371)
                let b=(71.5-Double(j))*width/(288*6371)
                var g=self;g.zoom=1
                let (y,x)=g.coordinate(a,b)!
                let r=Int(relief[max(0,min(5399,Int((90-y)*30)))*10800+max(0,min(10799,Int((x+180)*30)))])-128
                h.append(r<0 ? -1:Int(pow(Double(r)/1.2,2)))
            }
        }
        return Region(lat:lat,lon:lon,width:width,heights:h,name:"選択地域",source:"ETOPO 2022 • 2′")
    }
}
