import pyarrow.fs as fs, pyarrow.parquet as pq, concurrent.futures as cf, json, os, time, shapely
s3=fs.S3FileSystem(anonymous=True,region='us-west-2',proxy_options=os.environ['HTTPS_PROXY'],tls_ca_file_path='/root/.ccr/ca-bundle.crt')
BX=(-105.03,39.72,-104.95,39.768); R={}
for kind in('water','land_use'):
    base=f'overturemaps-us-west-2/release/2026-12-16.0/theme=base/type={kind}/'
    files=[f.path for f in s3.get_file_info(fs.FileSelector(base))]; t=time.time()
    def meta(p):
        m=pq.ParquetFile(s3.open_input_file(p)).metadata; nm=[m.schema.column(i).path for i in range(m.num_columns)]; ix={k:nm.index('bbox.'+k) for k in('xmin','xmax','ymin','ymax')}; o=[]
        for r in range(m.num_row_groups):
            g=m.row_group(r); s={k:g.column(i).statistics for k,i in ix.items()}
            if s['xmin'].min<=BX[2] and s['xmax'].max>=BX[0] and s['ymin'].min<=BX[3] and s['ymax'].max>=BX[1]: o.append((p,r))
        return o
    with cf.ThreadPoolExecutor(16) as ex: J=[x for l in ex.map(meta,files) for x in l]
    print(kind,len(files),len(J),time.time()-t,flush=True)
    def rd(j):
        f=pq.ParquetFile(s3.open_input_file(j[0])); bb=f.read_row_group(j[1],columns=['bbox']).column(0).to_pylist(); ix=[i for i,b in enumerate(bb) if b['xmin']<=BX[2] and b['xmax']>=BX[0] and b['ymin']<=BX[3] and b['ymax']>=BX[1]]
        if not ix: return []
        return [((x['names'] or {}).get('primary'),x['subtype'],x['class'],shapely.to_wkt(shapely.from_wkb(x['geometry']),rounding_precision=6)) for x in f.read_row_group(j[1],columns=['names','subtype','class','geometry']).take(ix).to_pylist()]
    with cf.ThreadPoolExecutor(8) as ex: R[kind]=[x for l in ex.map(rd,J) for x in l]
    print(len(R[kind]),time.time()-t,flush=True)
json.dump(R,open('/tmp/w/art/dnv.json','w'))
