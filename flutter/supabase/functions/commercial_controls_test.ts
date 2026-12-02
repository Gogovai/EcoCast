const assert = (v: unknown, msg: string) => { if (!v) throw new Error(msg); };
Deno.test('coin checkout, settlement, refunds and avatar publication use server controls', async () => {
  Deno.env.set('SUPABASE_URL','https://db.example.test');
  Deno.env.set('SUPABASE_SERVICE_ROLE_KEY','fixture');
  Deno.env.set('SUPABASE_ANON_KEY','fixture');
  Deno.env.set('PAYSTACK_SECRET_KEY','sk_live_fixture');
  const originalFetch = globalThis.fetch, originalServe = Deno.serve;
  let handle!: (req: Request) => Promise<Response>;
  const calls: string[] = [];
  let reference = '';
  let purchaseStatus = 'completed';
  let listedRefunds = [{id:91,transaction:55,amount:10,currency:'GHS',domain:'live',status:'processed'}];
  const totals: number[] = [];
  let storedImage = new Uint8Array();
  const json = (body: unknown) => Response.json(body);
  const call = (body: unknown, extra = {}) => handle(new Request('https://example.test/', {
    method:'POST',headers:{authorization:'Bearer fixture','content-type':'application/json',...extra},
    body:JSON.stringify(body),
  }));
  try {
    Deno.serve = ((handler: typeof handle) => {handle = handler;}) as unknown as typeof Deno.serve;
    globalThis.fetch = async (input, init) => {
      const req=new Request(input,init), path=new URL(req.url).pathname;
      calls.push(path);
      if(path==='/auth/v1/user') return json({id:'user-1',email:'test@example.test'});
      if(path.endsWith('/get_coin_packages'))return json([{CoinAmount:20,price:2,currency:'GHS'}]);
      if(path.endsWith('/record_paystack_charge')){
        const body=await req.json();reference=body.p_reference;
        assert(body.p_amount_cents===200,'server price'); return json({ok:true});
      }
      if(path==='/transaction/initialize'){
        assert(reference && reference===(await req.json()).reference,'ledger before checkout');
        return json({status:true,data:{reference,authorization_url:'https://checkout.paystack.com/fixture'}});
      }
      if(path==='/transaction/verify/'+reference) return json({status:true,data:{id:55,reference,amount:200,currency:'GHS',domain:'live',status:'success'}});
      if(path==='/refund'){
        const params=new URL(req.url).searchParams;
        assert(params.get('transaction')==='55','refund lookup scoped to verified transaction');
        const page=Number(params.get('page'));
        return json({status:true,data:listedRefunds.slice(page-1,page),meta:{pageCount:listedRefunds.length}});
      }
      if(path.endsWith('/reconcile_paystack_refund')){
        totals.push((await req.json()).p_total_cents);return json({ok:true});
      }
      if(path.endsWith('/coin_purchases'))return json({user_id:'user-1',amount_cents:200,status:purchaseStatus});
      if(path.endsWith('/complete_paystack_charge') || path.endsWith('/refund_paystack_charge')) return json({ok:true});
      if(path.startsWith('/storage/v1/object/avatars/user-1/')){
        storedImage=new Uint8Array(await req.arrayBuffer());return json({Key:path});
      }
      throw new Error('Unexpected fixture request '+path);
    };
    await import('./mobile-money-checkout/index.ts');
    assert((await call({mode:'availability'})).status===200,'availability');
    assert((await call({mode:'checkout',country_code:'NG',coins:20})).status===400,'GHS pricing');
    assert((await call({mode:'checkout',country_code:'GH',coins:20,amount_cents:50})).status===400,'stale quote');
    assert((await (await call({mode:'checkout',country_code:'GH',coins:20,amount_cents:200})).json()).url.startsWith('https://checkout.paystack.com/'),'hosted checkout');
    const key=await crypto.subtle.importKey('raw',new TextEncoder().encode('sk_live_fixture'),{name:'HMAC',hash:'SHA-512'},false,['sign']);
    const event=async(type:string,data:unknown)=>{
      const body={event:type,data};
      const mac=new Uint8Array(await crypto.subtle.sign('HMAC',key,new TextEncoder().encode(JSON.stringify(body))));
      return call(body,{'x-paystack-signature':Array.from(mac,b=>b.toString(16).padStart(2,'0')).join('')});
    };
    const paid={reference,amount:200,currency:'GHS',domain:'live',status:'success'};
    assert((await event('charge.success',{...paid,currency:'USD'})).status===500,'currency guard');
    assert((await event('charge.success',{...paid,domain:'test'})).status===500,'test isolation');
    assert((await event('charge.success',paid)).status===200,'settlement');
    const refund={transaction_reference:reference,amount:'10',currency:'GHS',domain:'live'};
    assert((await event('refund.processed',refund)).status===200 && totals.at(-1)===10,'processed partial');
    assert((await event('refund.processed',refund)).status===200 && totals.at(-1)===10,'replay sends same total');
    listedRefunds.push({...listedRefunds[0],id:92},{...listedRefunds[0],id:93,status:'pending'});
    assert((await event('refund.processed',refund)).status===200 && totals.at(-1)===20,'equal distinct refunds and pagination');
    assert((await event('refund.processed',{...refund,domain:'test'})).status===500,'test refund refused');
    assert((await event('refund.processed',{...refund,amount:180})).status===500,'unconfirmed refund refused');
    purchaseStatus='pending';
    assert((await (await call({mode:'status',reference})).json()).status==='success','delayed webhook recovery');
    assert(calls.includes('/transaction/verify/'+reference),'provider confirmed pending payment');
    assert((await event('refund.processed',refund)).status===500,'early refund retried');
    purchaseStatus='completed';
    listedRefunds.push({...listedRefunds[0],id:94,amount:180});
    assert((await event('refund.processed',{...refund,amount:180})).status===200 && totals.at(-1)===200,'full cumulative refund');
    assert(totals.length===4,'invalid and unsettled notifications never reach the wallet');

    await import('./upload-avatar/index.ts');
    const jpeg=(await import('npm:jpeg-js@0.4.4')).default;
    const encoded=jpeg.encode({width:1,height:1,data:new Uint8Array([50,70,90,255])},90).data;
    const upload=(body:Uint8Array)=>handle(new Request('https://example.test/',{method:'POST',headers:{authorization:'Bearer fixture'},body:new Uint8Array(body)}));
    assert((await upload(new Uint8Array([1,2,3]))).status===422,'invalid image refused');
    assert((await upload(new Uint8Array([...encoded,1,2,3]))).status===201,'valid image processed');
    assert(storedImage.at(-2)===255 && storedImage.at(-1)===217,'only re-encoded JPEG published');
  } finally {globalThis.fetch=originalFetch;Deno.serve=originalServe;}
});
