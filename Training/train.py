"""Fit softmax policies by regressing state-action returns from randomized rollouts.
One step represents a trip or a village production cycle in the reduced simulator.
"""
import json
import numpy as np

def roll(seed, village, n, steps, policy=None):
    rng = np.random.default_rng(seed)
    u = lambda: rng.random(n)
    hunger, thirst, debt, experience, trait, animal = [u() for _ in range(6)]
    samples = []
    for t in range(steps):
        rain, gift, water, danger = [1.*(u()<p) for p in (.24,.14,.14,.12)]
        night = np.full(n,float(t%12>8))
        debt = np.minimum(1,debt+.08+.6*danger)
        x = np.array([np.ones(n), hunger, thirst, debt, experience, trait, animal,
                      rain, gift, water, danger, night]).T
        if policy is None:
            action = rng.integers(5,size=n)
        else:
            action = (x@policy + rng.gumbel(size=(n,5))).argmax(axis=1)
        eat, drink, work, rest, meet = np.eye(5)[action].T
        if village:
            # farming, irrigation, rebuilding, rewilding and trade
            h = hunger+.12-.63*eat-.16*meet-.22*gift
            w = thirst+.14+.08*eat-.67*drink-.22*water-.16*rain
            d = debt-work*(.60+.12*experience)
            habitat = animal+.06*meet-.28*rest+.035
            benefit = 1.7*(animal**2-habitat.clip(0,1)**2)+meet*(.32+trait*.18)+work*danger*.52
            animal = habitat.clip(0,1)
        else:
            h = hunger+.1-eat*(.62+.32*gift)
            w = thirst+.14-drink*(.64+.25*water)
            d = debt-work*(.61+.18*experience)
            benefit = meet*(.18+trait*.3+animal*.18)+rest*(rain*.92+night*.95+danger*1.2)
            benefit += .55*(eat*gift+drink*water)-.32*animal*work
        before = hunger**2+thirst**2+debt**2
        after = np.maximum(0,h)**2+np.maximum(0,w)**2+np.maximum(0,d)**2
        reward = benefit+1.8*(before-after)-.7*((h>1)|(w>1))+.07*rng.normal(size=n)
        samples.append((x,action,reward))
        hunger,thirst,debt = [a.clip(0,1) for a in (h,w,d)]
        experience = np.minimum(1,experience+.05*work)
    return [np.concatenate(a) for a in zip(*samples)]

weights={}
for village,key in enumerate(['trip','village']):
    x,a,y = roll(842+village,village,4096,42)
    w = np.stack([np.linalg.lstsq(x[a==j],y[a==j],rcond=None)[0] for j in range(5)],axis=1)*3.25
    weights[key] = w.T.round(6).tolist()
    for seed in [53,291,769]:
        for mode in ['uniform','learned']:
            x,a,y=roll(seed,village,512,31,None if mode=='uniform' else w)
            print(key,seed,mode,'mean return',round(y.mean(),4),
                  'eat/farm with high vs low deficit',*[round((a[c]==0).mean(),3) for c in [x[:,1]>.68,x[:,1]<.28]])
with open('Assets/policy.json','w') as out:
    json.dump(dict(version=1,**weights),out,indent=2)
