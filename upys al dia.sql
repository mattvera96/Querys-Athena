select ma.member_id, ma.event_type_id, sum(CAST(ma.points AS bigint)* CAST(ma.movement_type AS bigint)) 
from loyalty.member_account ma  
inner join loyalty."event" e 
on e.event_id = ma.event_id
where ma.member_id = '5b248e84-689b-4816-9031-e2377350b1e3'
-- and ma.event_type_id  = 25
and ma.last_update between '2025-04-01' AND '2025-04-30'
and ma.movement_type = 1
group by ma.member_id,  ma.event_type_id



select ma.member_id, ma.event_type_id, sum(CAST(ma.points AS bigint)* CAST(ma.movement_type AS bigint)) 
from itti_staging.member_account ma  
inner join itti_staging.itti_loyalty_loyalty_event  e 
on e.event_id = ma.event_id
where ma.member_id = '5b248e84-689b-4816-9031-e2377350b1e3'
group by ma.member_id,  ma.event_type_id
order by ma.event_type_id


--- detalles reu -----
/*
	Dias de corrida del core de upys = solo dia habiles
	Identificar
*/
