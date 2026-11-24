whenever sqlerror exit sql.sqlcode rollback
begin
  fulfilment.register_product('&1','Concurrent Fixture');
  fulfilment.register_location('&1','Fixture Location');
  fulfilment.receive_stock('&1-R','tester','Opening last unit','&1','&1',1);
  fulfilment.open_order('&1-ONE','tester','Enter first order','&1-A','DEMO');
  fulfilment.open_order('&1-TWO','tester','Enter second order','&1-B','DEMO');
end;
/
commit;
exit success
