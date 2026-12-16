"""Soluções independentes para verificar os estímulos do servidor de teste."""
def solve(p):
    z=p['region']
    b=p['board']
    h,c,k=b['hints'],b['cards'],b['count']
    values=[]
    if z==1:
        x=h[-1]
        for j in range(k):
            x+=h[j%2+1]-h[j%2]
            values.append(x)
    elif z==2:
        values=b['flash']
    elif z==3:
        values=[10*h[v//10-1]+h[v%10-1] for v in b['cipher']]
    elif z==4:
        def paths(node,used):
            if len(used)==k:
                if node==h[1]: yield used
                return
            for v in c:
                if v//100==node and v not in used:
                    yield from paths(v%100,used+[v])
        values,=paths(h[0],[])
    elif z==5:
        v,r=h
        for _ in range(k):
            v=sum(1<<((i+r)%8) for i in range(8) if v & (1<<i))
            values.append(v)
    elif z==6:
        values=[sum(((v>>i)&1)<<j for j,v in enumerate(reversed(h))) for i in range(k)]
    assert len(set(values))==k and len(set(c))==len(c)
    return [c.index(v)+1 for v in values]
