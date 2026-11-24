whenever sqlerror exit sql.sqlcode rollback
set define off
declare
  n number;
begin
  select count(*) into n from ful_product where sku='GEAR-24';
  if n=0 then fulfilment.register_product('GEAR-24','Gear Kit 24'); end if;
  select count(*) into n from ful_product where sku='SEAL-11';
  if n=0 then fulfilment.register_product('SEAL-11','Seal Assembly 11'); end if;
  select count(*) into n from ful_location where code='BLR';
  if n=0 then fulfilment.register_location('BLR','Bengaluru Distribution Centre'); end if;
  select count(*) into n from ful_location where code='PUN';
  if n=0 then fulfilment.register_location('PUN','Pune Distribution Centre'); end if;

  fulfilment.receive_stock('DEMO-GEAR-R1','fixture','Opening inventory','GEAR-24','BLR',2);
  fulfilment.receive_stock('DEMO-SEAL-R1','fixture','Opening inventory','SEAL-11','PUN',14);
  fulfilment.open_order('DEMO-104-OPEN','fixture','Open synthetic wholesale order','DEMO-104','DEMO-CUSTOMER');
  fulfilment.add_line('DEMO-104-ADD-1','fixture','Allocate gear kits','DEMO-104',1,'GEAR-24','BLR',3);
  fulfilment.open_order('DEMO-105-OPEN','fixture','Open synthetic assembly order','DEMO-105','DEMO-CUSTOMER');
  fulfilment.add_line('DEMO-105-ADD-1','fixture','Allocate seal assemblies','DEMO-105',1,'SEAL-11','PUN',4);
end;
/
commit;
