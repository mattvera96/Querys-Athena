WITH seller_aux AS (
    SELECT
        *,
        ROW_NUMBER() OVER(PARTITION BY id ORDER BY DATE(partition_date) DESC) AS rn
    FROM
        "upay_staging"."upay_comercios_seller"
    GROUP BY
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, DATE(partition_date)
),

seller AS (
    SELECT * FROM seller_aux WHERE rn = 1
),

merchant_account_aux AS (
    SELECT
        s.id,
        s.number_account,
        s.external_id,
        ROW_NUMBER() OVER(PARTITION BY id ORDER BY DATE(partition_date) DESC) AS rn
    FROM
        "upay_staging"."upay_comercios_merchant_account" s
    GROUP BY
        1, 2, 3, DATE(partition_date)
),

merchant_account AS (
    SELECT * FROM merchant_account_aux WHERE rn = 1
),

merchant_aux AS (
    SELECT
        CONCAT(s.id, MAX(s.partition_date)) AS pk,
        s.id,
        s.legal_document_number,
        s.name,
        s.code,
        s.identity_card_number,
        ROW_NUMBER() OVER(PARTITION BY id ORDER BY DATE(partition_date) DESC) AS rn
    FROM
        "upay_staging"."upay_comercios_merchant" s
    GROUP BY
        2, 3, 4, 5, 6, DATE(partition_date)
),

merchant AS (
    SELECT * FROM merchant_aux WHERE rn = 1
),

bank AS (
    SELECT
        id,
        bank_name
    FROM
        upay_staging.upay_comercios_bank
    WHERE
        partition_date = (SELECT MAX(partition_date) FROM "upay_staging"."upay_comercios_bank")
),

seller_final AS (
    SELECT
        /*comercio = sucursal*/
        seller.id AS id_sucursal,
        seller.seller_code AS cod_sucursal,
        LOWER(seller.name) AS nombre,
        LOWER(TRIM(seller.status)) AS desc_estado,
        LOWER(TRIM(seller.department)) AS departamento,
        LOWER(TRIM(seller.neighborhood)) AS barrio,
        LOWER(TRIM(seller.address)) AS direccion,
        seller.postal_code AS cod_postal,
        LOWER(TRIM(seller.seller_type)) AS tipo_vendedor,
        LOWER(seller.email) AS correo_electronico,
        TRIM(seller.phone) AS nro_telefono,
        seller.seller_owner_id AS id_propietario,
        seller.channel AS canal,
        DATE(CAST(DATE_PARSE(SUBSTR(seller.approval_date, 1, 19), '%Y-%m-%dT%H:%i:%s') AS TIMESTAMP)) AS dt_fecha_aprobacion,
        CAST(DATE_PARSE(SUBSTR(seller.created_at, 1, 19), '%Y-%m-%dT%H:%i:%s') AS TIMESTAMP) AS ts_fecha_creacion,
        DATE(CAST(DATE_PARSE(SUBSTR(seller.created_at, 1, 19), '%Y-%m-%dT%H:%i:%s') AS TIMESTAMP)) AS dt_fecha_creacion,
        DATE(CAST(DATE_PARSE(SUBSTR(seller.updated_at, 1, 19), '%Y-%m-%dT%H:%i:%s') AS TIMESTAMP)) AS dt_fecha_actualizacion,
        DATE(CAST(DATE_PARSE(SUBSTR(seller.status_updated_date, 1, 19), '%Y-%m-%dT%H:%i:%s') AS TIMESTAMP)) AS dt_fecha_actualizacion_estado,
        seller.seller_owner_id,
        /*Merchant = Cadena*/
        mer.legal_document_number AS nro_documento,
        LOWER(mer.name) AS nombre_cadena,
        mer.code AS cod_cadena,
        mer.identity_card_number AS identity_card_number,
        /*Cuenta del merchant*/
        LOWER(b.bank_name) AS desc_banco,
        merchant.number_account AS cod_nro_cuenta,
        merchant.external_id AS id_external,
        /*Comercio Datos geo*/
        seller.latitude,
        seller.longitude,
        CAST(current_timestamp AS TIMESTAMP) AS ingested_timestamp,
        seller.partition_date
    FROM
        seller
        LEFT JOIN merchant_account merchant ON merchant.id = seller.merchant_account_id
        LEFT JOIN merchant mer ON mer.id = seller.merchant_id
        LEFT JOIN bank b ON b.id = seller.bank_id
)

select id_sucursal,
       cod_sucursal,
       CASE 
        WHEN UPPER(nombre) LIKE '%ALEMANIA CELL%' THEN 'ALEMANIA CELL'
        WHEN UPPER(nombre) LIKE '%MULTITECH%' THEN 'MULTITECH'
        WHEN UPPER(nombre) LIKE '%VERDAD CONSECUENCIA%' THEN 'VERDAD CONSECUENCIA'
        WHEN UPPER(nombre) LIKE '%EL RECREO%' THEN 'EL RECREO'
        WHEN UPPER(nombre) LIKE '%SHOPPING LION%' THEN 'SHOPPING LION'
        WHEN UPPER(nombre) LIKE '%SUPER OFERTAS%' THEN 'SUPER OFERTAS'
        WHEN UPPER(nombre) LIKE '%PATACHOCA%' THEN 'PATACHOCA'
        WHEN UPPER(nombre) LIKE '%CEI CALZADOS%' THEN 'CEI CALZADOS'
        WHEN UPPER(nombre) LIKE '%BOX SPORT%' THEN 'BOX SPORT'
        WHEN UPPER(nombre) LIKE '%META SPORT%' THEN 'META SPORT'
        WHEN UPPER(nombre) LIKE '%360%' THEN '360'
        WHEN UPPER(nombre) LIKE '%FERRESHOP%' THEN 'FERRESHOP'
        WHEN UPPER(nombre) LIKE '%PILAR%' THEN 'PILAR'
        WHEN UPPER(nombre) LIKE '%ESKALA%' THEN 'ESKALA'
        WHEN UPPER(nombre) LIKE '%BOMBAY PALACE%' THEN 'BOMBAY PALACE'
        WHEN UPPER(nombre) LIKE '%ENEACHE%' THEN 'ENEACHE'
        WHEN UPPER(nombre) LIKE '%LUPO DAMA%' THEN 'LUPO DAMA'
        WHEN UPPER(nombre) LIKE '%XSETERA%' THEN 'XSETERA'
        WHEN UPPER(nombre) LIKE '%KALUA%' THEN 'KALUA'
        WHEN UPPER(nombre) LIKE '%RONDINA%' THEN 'RONDINA'
        WHEN UPPER(nombre) LIKE '%LUOMO%' THEN 'LUOMO'
        WHEN UPPER(nombre) LIKE '%PATROL%' THEN 'PATROL'
        WHEN UPPER(nombre) LIKE '%CONDOR%' THEN 'CONDOR'
        WHEN UPPER(nombre) LIKE '%GOTITAS%' THEN 'GOTITAS'
        WHEN UPPER(nombre) LIKE '%LUMIJO BY SANDALO%' THEN 'LUMIJO BY SANDALO'
        WHEN UPPER(nombre) LIKE '%MUSIC HALL%' THEN 'MUSIC HALL'
        WHEN UPPER(nombre) LIKE '%LIBROS PARA TODOS%' THEN 'LIBROS PARA TODOS'
        WHEN UPPER(nombre) LIKE '%EL LECTOR%' THEN 'EL LECTOR'
        WHEN UPPER(nombre) LIKE '%OPTICA REGAL%' THEN 'OPTICA REGAL'
        WHEN UPPER(nombre) LIKE '%EURO LENTES%' THEN 'EURO LENTES'
        WHEN UPPER(nombre) LIKE '%JOSEFINA%' THEN 'JOSEFINA'
        WHEN UPPER(nombre) LIKE '%ARTESANO JOYAS%' THEN 'ARTESANO JOYAS'
        WHEN UPPER(nombre) LIKE '%EGNY ECKERT%' THEN 'EGNY ECKERT'
        WHEN UPPER(nombre) LIKE '%FUZION%' THEN 'FUZION'
        WHEN UPPER(nombre) LIKE '%DI ORO%' THEN 'DI ORO'
        WHEN UPPER(nombre) LIKE '%EL ZAPATON%' THEN 'EL ZAPATON'
        WHEN UPPER(nombre) LIKE '%ZEPPELIN%' THEN 'ZEPPELIN'
        WHEN UPPER(nombre) LIKE '%FITWAY%' THEN 'FITWAY'
        WHEN UPPER(nombre) LIKE '%RADIOSHACK%' THEN 'RADIOSHACK'
        WHEN UPPER(nombre) LIKE '%ROCHESTER%' THEN 'ROCHESTER'
        WHEN UPPER(nombre) LIKE '%PASOS CALZADOS%' THEN 'PASOS CALZADOS'
        WHEN UPPER(nombre) LIKE '%LA CLAVE%' THEN 'LA CLAVE'
        WHEN UPPER(nombre) LIKE '%TL MULTIMARCAS%' THEN 'TL MULTIMARCAS'
        WHEN UPPER(nombre) LIKE '%CANARD%' THEN 'CANARD'
        WHEN UPPER(nombre) LIKE '%LUPO CABALLEROS%' THEN 'LUPO CABALLEROS'
        WHEN UPPER(nombre) LIKE '%VAGOS%' THEN 'VAGOS'
        WHEN UPPER(nombre) LIKE '%MANZANILLAS%' THEN 'MANZANILLAS'
        WHEN UPPER(nombre) LIKE '%MULTISILVER%' THEN 'MULTISILVER'
        WHEN UPPER(nombre) LIKE '%EURO JOYAS%' THEN 'EURO JOYAS'
        WHEN UPPER(nombre) LIKE '%ARTE JOYAS%' THEN 'ARTE JOYAS'
        WHEN UPPER(nombre) LIKE '%RUTA 66%' THEN 'RUTA 66'
        WHEN UPPER(nombre) LIKE '%SMART HOUSE%' THEN 'SMART HOUSE'
        WHEN UPPER(nombre) LIKE '%ELITTE%' THEN 'ELITTE'
        WHEN UPPER(nombre) LIKE '%PAPER WORD%' THEN 'PAPER WORD'
        WHEN UPPER(nombre) LIKE '%GONZALEZ GIMENEZ%' THEN 'GONZALEZ GIMENEZ'
        WHEN UPPER(nombre) LIKE '%VIP SHOP%' THEN 'VIP SHOP'
        WHEN UPPER(nombre) LIKE '%TIQUICHUELA%' THEN 'TIQUICHUELA'
        WHEN UPPER(nombre) LIKE '%TODO MODA%' THEN 'TODO MODA'
        WHEN UPPER(nombre) LIKE '%BRAVE%' THEN 'BRAVE'
        WHEN UPPER(nombre) LIKE '%CERO GRADO%' THEN 'CERO GRADO'
        WHEN UPPER(nombre) LIKE '%O BOTICARIO%' THEN 'O BOTICARIO'
        WHEN UPPER(nombre) LIKE '%CONSTRUSHOPPING%' THEN 'CONSTRUSHOPPING'
        WHEN UPPER(nombre) LIKE '%SALLUSTRO%' THEN 'SALLUSTRO'
        WHEN UPPER(nombre) LIKE '%FUSCHIA%' THEN 'FUSCHIA'
        WHEN UPPER(nombre) LIKE '%CINES MULTIPLAZA%' THEN 'CINES MULTIPLAZA'
        WHEN UPPER(nombre) LIKE '%SMART FIT%' THEN 'SMART FIT'
        WHEN UPPER(nombre) LIKE '%BAZAR CREATIVO%' THEN 'BAZAR CREATIVO'
        WHEN UPPER(nombre) LIKE '%BAR DE CEJAS%' THEN 'BAR DE CEJAS'
        WHEN UPPER(nombre) LIKE '%BETHEL%' THEN 'BETHEL'
        WHEN UPPER(nombre) LIKE '%CHARME%' THEN 'CHARME'
        WHEN UPPER(nombre) LIKE '%ESPACIO SANTORINI%' THEN 'ESPACIO SANTORINI'
        WHEN UPPER(nombre) LIKE '%FISIO FIT%' THEN 'FISIO FIT'
        WHEN UPPER(nombre) LIKE '%GUAPA SPA DE UNAS%' THEN 'GUAPA SPA DE UNAS'
        WHEN UPPER(nombre) LIKE '%GUAPA SPA DE UÑAS%' THEN 'GUAPA SPA DE UÑAS'
        WHEN UPPER(nombre) LIKE '%JOSEPH COIFFURE%' THEN 'JOSEPH COIFFURE'
        WHEN UPPER(nombre) LIKE '%LA GUARIDA BARBEROS%' THEN 'LA GUARIDA BARBEROS'
        WHEN UPPER(nombre) LIKE '%NUTRIFIT%' THEN 'NUTRIFIT'
        WHEN UPPER(nombre) LIKE '%PIEL+SANA%' THEN 'PIEL+SANA'
        WHEN UPPER(nombre) LIKE '%RAIO BEMBA%' THEN 'RAIO BEMBA'
        WHEN UPPER(nombre) LIKE '%SPA NAILS%' THEN 'SPA NAILS'
        WHEN UPPER(nombre) LIKE '%BIGGIE %' THEN 'BIGGIE '
        WHEN UPPER(nombre) LIKE '%SUP.REAL%' THEN 'CADENA REAL'
        WHEN UPPER(nombre) LIKE '%SHOPPING MARIANO%' THEN 'SHOPPING MARIANO'
        WHEN UPPER(nombre) LIKE '%COPETROL%' THEN 'COPETROL'
        WHEN UPPER(nombre) LIKE '%ENEX%' THEN 'ENEX'
        WHEN UPPER(nombre) LIKE '%PETROBRAS%' THEN 'PETROBRAS'
        WHEN UPPER(nombre) LIKE '%PETROMAX%' THEN 'PETROMAX'
        WHEN UPPER(nombre) LIKE '%CONTO%' THEN 'CONTO'
        WHEN UPPER(nombre) LIKE '%CLUB AVIRÚ%' THEN 'CLUB AVIRÚ'
        WHEN UPPER(nombre) LIKE '%CLUB AVIRU%' THEN 'CLUB AVIRU'
        WHEN UPPER(nombre) LIKE '%CLUB BENJAMIN HOCKIN%' THEN 'CLUB BENJAMIN HOCKIN'
        WHEN UPPER(nombre) LIKE '%CLUB FITNESS%' THEN 'CLUB FITNESS'
        WHEN UPPER(nombre) LIKE '%CLUB JESSICA SANTACRUZ%' THEN 'CLUB JESSICA SANTACRUZ'
        WHEN UPPER(nombre) LIKE '%DESAFÍO MBARETE%' THEN 'DESAFÍO MBARETE'
        WHEN UPPER(nombre) LIKE '%FANÁTICOS%' THEN 'FANÁTICOS'
        WHEN UPPER(nombre) LIKE '%FANATICOS%' THEN 'FANATICOS'
        WHEN UPPER(nombre) LIKE '%DISTRITO BREWING CO%' THEN 'DISTRITO BREWING CO'
        WHEN UPPER(nombre) LIKE '%ANGER ROOM%' THEN 'ANGER ROOM'
        WHEN UPPER(nombre) LIKE '%TUTI%' THEN 'TUTI'
        WHEN UPPER(nombre) LIKE '%WEB TICKETEA%' THEN 'WEB TICKETEA'
        WHEN UPPER(nombre) LIKE '%EXPO SUR%' THEN 'EXPO SUR'
        WHEN UPPER(nombre) LIKE '%GIGANET%' THEN 'GIGANET'
        WHEN UPPER(nombre) LIKE '%LE CLUB RESTO%' THEN 'LE CLUB RESTO'
        WHEN UPPER(nombre) LIKE '%LIFE POD%' THEN 'LIFE POD'
        WHEN UPPER(nombre) LIKE '%VR ASADOS%' THEN 'VR ASADOS'
        WHEN UPPER(nombre) LIKE '%ASISMED DRUGSTORE%' THEN 'ASISMED DRUGSTORE'
        WHEN UPPER(nombre) LIKE '%DRUGSTORE%' THEN 'DRUGSTORE'
        WHEN UPPER(nombre) LIKE '%FARMACENTER%' THEN 'FARMACENTER'
        WHEN UPPER(nombre) LIKE '%FARMACIA ENERGY%' THEN 'FARMACIA ENERGY'
        WHEN UPPER(nombre) LIKE '%FARMACIA SAN JOSÉ%' THEN 'FARMACIA SAN JOSÉ'
        WHEN UPPER(nombre) LIKE '%FARMACIA VICENTE SCAVONE%' THEN 'FARMACIA VICENTE SCAVONE'
        WHEN UPPER(nombre) LIKE '%FARMATOTAL%' THEN 'FARMATOTAL'
        WHEN UPPER(nombre) LIKE '%GNC%' THEN 'GNC'
        WHEN UPPER(nombre) LIKE '%SPORT HOUSE%' THEN 'SPORT HOUSE'
        WHEN UPPER(nombre) LIKE '%CEROGRADO%' THEN 'CEROGRADO'
        WHEN UPPER(nombre) LIKE '%COMPLOT%' THEN 'COMPLOT'
        WHEN UPPER(nombre) LIKE '%LUPO%' THEN 'LUPO'
        WHEN UPPER(nombre) LIKE '%JEAN VERNIER%' THEN 'JEAN VERNIER'
        WHEN UPPER(nombre) LIKE '%SANDALO%' THEN 'SANDALO'
        WHEN UPPER(nombre) LIKE '%BACO%' THEN 'BACO'
        WHEN UPPER(nombre) LIKE '%PAATS & PAATS%' THEN 'PAATS & PAATS'
        WHEN UPPER(nombre) LIKE '%OUTDOORS%' THEN 'OUTDOORS'
        WHEN UPPER(nombre) LIKE '%BOHEMIA%' THEN 'BOHEMIA'
        WHEN UPPER(nombre) LIKE '%FLORIDA SHOPPING%' THEN 'FLORIDA SHOPPING'
        WHEN UPPER(nombre) LIKE '%PATROL JEANS%' THEN 'PATROL JEANS'
        WHEN UPPER(nombre) LIKE '%FERIA PALMEAR%' THEN 'FERIA PALMEAR'
        WHEN UPPER(nombre) LIKE '%BAR SANDWICH%' THEN 'BAR SANDWICH'
        WHEN UPPER(nombre) LIKE '%LOMITERIA ARIAS%' THEN 'LOMITERIA ARIAS'
        WHEN UPPER(nombre) LIKE '%FIESTA UENO SUDAMERICANA%' THEN 'FIESTA UENO SUDAMERICANA'
        WHEN UPPER(nombre) LIKE '%HUMO & CO%' THEN 'HUMO & CO'
        WHEN UPPER(nombre) LIKE '%BACON%' THEN 'BACON'
        WHEN UPPER(nombre) LIKE '%MILANGERO%' THEN 'MILANGERO'
        WHEN UPPER(nombre) LIKE '%POCKET PIZZA%' THEN 'POCKET PIZZA'
        WHEN UPPER(nombre) LIKE '%SMASHER HAMBURGUESAS%' THEN 'SMASHER HAMBURGUESAS'
        WHEN UPPER(nombre) LIKE '%AMSTEL%' THEN 'AMSTEL'
        WHEN UPPER(nombre) LIKE '%DON VITO%' THEN 'DON VITO'
        WHEN UPPER(nombre) LIKE '%LA TABLA GOURMET%' THEN 'LA TABLA GOURMET'
        WHEN UPPER(nombre) LIKE '%LA TORRE PIZA%' THEN 'LA TORRE PIZA'
        WHEN UPPER(nombre) LIKE '%CARGA UBAND%' THEN 'CARGA UBAND'
        WHEN UPPER(nombre) LIKE '%COCA COLA%' THEN 'COCA COLA'
        WHEN UPPER(nombre) LIKE '%FACES%' THEN 'FACES'
        WHEN UPPER(nombre) LIKE '%CAPITAO ASUNCION%' THEN 'CAPITAO ASUNCION'
        WHEN UPPER(nombre) LIKE '%SACRAMENTO CARMELITAS%' THEN 'SACRAMENTO CARMELITAS'
        WHEN UPPER(nombre) LIKE '%GITANO%' THEN 'GITANO'
        WHEN UPPER(nombre) LIKE '%INDIGO%' THEN 'INDIGO'
        WHEN UPPER(nombre) LIKE '%ISIDORO%' THEN 'ISIDORO'
        WHEN UPPER(nombre) LIKE '%MORGAN%' THEN 'MORGAN'
        WHEN UPPER(nombre) LIKE '%LA ESQUINITA%' THEN 'LA ESQUINITA'
        WHEN UPPER(nombre) LIKE '%KILKENNY%' THEN 'KILKENNY'
        WHEN UPPER(nombre) LIKE '%EL NACIDO%' THEN 'EL NACIDO'
        WHEN UPPER(nombre) LIKE '%MONKEY JACK%' THEN 'MONKEY JACK'
        WHEN UPPER(nombre) LIKE '%GREEN HOUSE%' THEN 'GREEN HOUSE'
        WHEN UPPER(nombre) LIKE '%JACKS TERRACE%' THEN 'JACKS TERRACE'
        WHEN UPPER(nombre) LIKE '%ATLANTIS EVENTOS%' THEN 'ATLANTIS EVENTOS'
        WHEN UPPER(nombre) LIKE '%SACRAMENTO CENTRAL%' THEN 'SACRAMENTO CENTRAL'
        WHEN UPPER(nombre) LIKE '%LA FERNETERIA%' THEN 'LA FERNETERIA'
        WHEN UPPER(nombre) LIKE '%COVER%' THEN 'COVER'
        WHEN UPPER(nombre) LIKE '%BAMBUDHA%' THEN 'BAMBUDHA'
        WHEN UPPER(nombre) LIKE '%CAPITAO SAN LORENZO%' THEN 'CAPITAO SAN LORENZO'
        WHEN UPPER(nombre) LIKE '%AMANDAU%' THEN 'AMANDAU'
        WHEN UPPER(nombre) LIKE '%ASU BOWLING%' THEN 'ASU BOWLING'
        WHEN UPPER(nombre) LIKE '%BODOQUE MONTOYA%' THEN 'BODOQUE MONTOYA'
        WHEN UPPER(nombre) LIKE '%BRASEIRO GRILL%' THEN 'BRASEIRO GRILL'
        WHEN UPPER(nombre) LIKE '%DOÑA CHIPA%' THEN 'DOÑA CHIPA'
        WHEN UPPER(nombre) LIKE '%ELFOS COMPAY%' THEN 'ELFOS COMPAY'
        WHEN UPPER(nombre) LIKE '%FUGALINE%' THEN 'FUGALINE'
        WHEN UPPER(nombre) LIKE '%JA-VIRÁ%' THEN 'JA-VIRÁ'
        WHEN UPPER(nombre) LIKE '%JUANA Y LOS JUGOS%' THEN 'JUANA Y LOS JUGOS'
        WHEN UPPER(nombre) LIKE '%LA MILANESA%' THEN 'LA MILANESA'
        WHEN UPPER(nombre) LIKE '%LUCAS GRILL%' THEN 'LUCAS GRILL'
        WHEN UPPER(nombre) LIKE '%MCDONALD%' THEN 'MCDONALD'
        WHEN UPPER(nombre) LIKE '%MOSTAZA%' THEN 'MOSTAZA'
        WHEN UPPER(nombre) LIKE '%MULTI HELADOS%' THEN 'MULTI HELADOS'
        WHEN UPPER(nombre) LIKE '%ÑA EUSTAQUIA%' THEN 'ÑA EUSTAQUIA'
        WHEN UPPER(nombre) LIKE '%ÑA VIRGINIA%' THEN 'ÑA VIRGINIA'
        WHEN UPPER(nombre) LIKE '%PIZZA HUT%' THEN 'PIZZA HUT'
        WHEN UPPER(nombre) LIKE '%PORTOBELO%' THEN 'PORTOBELO'
        WHEN UPPER(nombre) LIKE '%QUIERO FRUTA%' THEN 'QUIERO FRUTA'
        WHEN UPPER(nombre) LIKE '%SAMMY%' THEN 'SAMMYS PIZZA'
        WHEN UPPER(nombre) LIKE '%SANDOICHI%' THEN 'SANDOICHI'
        WHEN UPPER(nombre) LIKE '%TODO RICO%' THEN 'TODO RICO'
        WHEN UPPER(nombre) LIKE '%ULTRA ACAÍ%' THEN 'ULTRA ACAÍ'
        WHEN UPPER(nombre) LIKE '%RESTAURANT PLAYA ENCARNACION%' THEN 'RESTAURANT PLAYA ENCARNACION'
        WHEN UPPER(nombre) LIKE '%BURGER KING%' THEN 'BURGER KING'
        WHEN UPPER(nombre) LIKE '%LA NUTRY%' THEN 'LA NUTRY'
        WHEN UPPER(nombre) LIKE '%DASHFIT CROSS%' THEN 'DASHFIT CROSS'
        WHEN UPPER(nombre) LIKE '%LOMILANDIA%' THEN 'LOMILANDIA'
        WHEN UPPER(nombre) LIKE '%PIZZA CHEFF%' THEN 'PIZZA CHEFF'
        WHEN UPPER(nombre) LIKE '%A LO DE TORETTO%' THEN 'A LO DE TORETTO'
        WHEN UPPER(nombre) LIKE '%BELLINI%' THEN 'BELLINI'
        WHEN UPPER(nombre) LIKE '%CHELATO%' THEN 'CHELATO'
        WHEN UPPER(nombre) LIKE '%DOMINOS PIZZA%' THEN 'DOMINOS PIZZA'
        WHEN UPPER(nombre) LIKE '%DON BERTI%' THEN 'DON BERTI'
        WHEN UPPER(nombre) LIKE '%ESE LUGAR!%' THEN 'ESE LUGAR!'
        WHEN UPPER(nombre) LIKE '%KALA POKE%' THEN 'KALA POKE'
        WHEN UPPER(nombre) LIKE '%MASAPAN%' THEN 'MASAPAN'
        WHEN UPPER(nombre) LIKE '%MOSHI MOSHI%' THEN 'MOSHI MOSHI'
        WHEN UPPER(nombre) LIKE '%MUNDO MOGUL%' THEN 'MUNDO MOGUL'
        WHEN UPPER(nombre) LIKE '%NACIÓN SUSHI%' THEN 'NACIÓN SUSHI'
        WHEN UPPER(nombre) LIKE '%NO MAMES WEY%' THEN 'NO MAMES WEY'
        WHEN UPPER(nombre) LIKE '%NUTRITIVA STORE%' THEN 'NUTRITIVA STORE'
        WHEN UPPER(nombre) LIKE '%OLAPOKE%' THEN 'OLAPOKE'
        WHEN UPPER(nombre) LIKE '%PORCHETTA%' THEN 'PORCHETTA'
        WHEN UPPER(nombre) LIKE '%SHANGRI-LA%' THEN 'SHANGRI-LA'
        WHEN UPPER(nombre) LIKE '%SURF CAFE%' THEN 'SURF CAFE'
        WHEN UPPER(nombre) LIKE '%TÍA LAURA%' THEN 'TÍA LAURA'
        WHEN UPPER(nombre) LIKE '%URBANO CAFE%' THEN 'URBANO CAFE'
        WHEN UPPER(nombre) LIKE '%WERKING%' THEN 'WERKING'
        WHEN UPPER(nombre) LIKE '%HENDYLA%' THEN 'HENDYLA'
        WHEN UPPER(nombre) LIKE '%KOALA%' THEN 'KOALA'
        WHEN UPPER(nombre) LIKE '%TICKETEA%' THEN 'TICKETEA'
        WHEN UPPER(nombre) LIKE '%MONCHIS%' THEN 'MONCHIS'
        WHEN UPPER(nombre) LIKE '%MUV%' THEN 'MUV'
        WHEN UPPER(nombre) LIKE '%NATANIA%' THEN 'NATANIA'
        WHEN UPPER(nombre) LIKE '%ECO CONTROL%' THEN 'ECO CONTROL'
        WHEN UPPER(nombre) LIKE '%ESSEN%' THEN 'ESSEN'
        WHEN UPPER(nombre) LIKE '%IMAG%' THEN 'IMAG'
        WHEN UPPER(nombre) LIKE '%LASO & RUGS%' THEN 'LASO & RUGS'
        WHEN UPPER(nombre) LIKE '%OFFICE DESIGN%' THEN 'OFFICE DESIGN'
        WHEN UPPER(nombre) LIKE '%APOSTÓLICO SAN JOSÉ%' THEN 'APOSTÓLICO SAN JOSÉ'
        WHEN UPPER(nombre) LIKE '%PAGOPAR%' THEN 'PAGOPAR'
        WHEN UPPER(nombre) LIKE '%PEAJES%' THEN 'PEAJES'
        WHEN UPPER(nombre) LIKE '%PETROPAR%' THEN 'PETROPAR'
        WHEN UPPER(nombre) LIKE '%SIGO%' THEN 'SIGO'
        WHEN UPPER(nombre) LIKE '%G5 EVENTOS 1%' THEN 'G5 EVENTOS 1'
        WHEN UPPER(nombre) LIKE '%G5 EVENTOS 2%' THEN 'G5 EVENTOS 2'
        WHEN UPPER(nombre) LIKE '%PUKA%' THEN 'PUKA'
        WHEN UPPER(nombre) LIKE '%DELIMARKET%' THEN 'DELIMARKET'
        WHEN UPPER(nombre) LIKE '%SUP.STOCK%' THEN 'STOCK'
        WHEN UPPER(nombre) LIKE '%SUPERSEIS%' THEN 'SUPERSEIS'
        WHEN UPPER(nombre) LIKE '%SUDAMERICANA - ENTRADAS%' THEN 'SUDAMERICANA - ENTRADAS'
        WHEN UPPER(nombre) LIKE '%AHORRAZO%' THEN 'AHORRAZO'
        WHEN UPPER(nombre) LIKE '%ARCHI%' THEN 'ARCHI'
        WHEN UPPER(nombre) LIKE '%ARETÉ%' THEN 'ARETÉ'
        WHEN UPPER(nombre) LIKE '%CASA GRUTTER%' THEN 'CASA GRUTTER'
        WHEN UPPER(nombre) LIKE '%CASA PARANÁ%' THEN 'CASA PARANÁ'
        WHEN UPPER(nombre) LIKE '%CENTRO COMERCIAL DEISY%' THEN 'CENTRO COMERCIAL DEISY'
        WHEN UPPER(nombre) LIKE '%COPEMARKET%' THEN 'COPEMARKET'
        WHEN UPPER(nombre) LIKE '%FERREX%' THEN 'FERREX'
        WHEN UPPER(nombre) LIKE '%HOME EXPERT%' THEN 'HOME EXPERT'
        WHEN UPPER(nombre) LIKE '%KINGO%' THEN 'KINGO'
        WHEN UPPER(nombre) LIKE '%LA BODEGA DEL MUNDO%' THEN 'LA BODEGA DEL MUNDO'
        WHEN UPPER(nombre) LIKE '%LOS JARDINES%' THEN 'LOS JARDINES'
        WHEN UPPER(nombre) LIKE '%LUISITO%' THEN 'LUISITO'
        WHEN UPPER(nombre) LIKE '%PLUB%' THEN 'PLUB'
        WHEN UPPER(nombre) LIKE '%PRYCA%' THEN 'PRYCA'
        WHEN UPPER(nombre) LIKE '%RUBENCITO COMERCIAL%' THEN 'RUBENCITO COMERCIAL'
        WHEN UPPER(nombre) LIKE '%SEMAR%' THEN 'SEMAR'
        WHEN UPPER(nombre) LIKE '%SHOP MARKET%' THEN 'SHOP MARKET'
        WHEN UPPER(nombre) LIKE '%SPAR%' THEN 'SPAR'
        WHEN UPPER(nombre) LIKE '%SUPERMERCADO COLÓN%' THEN 'SUPERMERCADO COLÓN'
        WHEN UPPER(nombre) LIKE '%SUPERMERCADO H Y V%' THEN 'SUPERMERCADO H Y V'
        WHEN UPPER(nombre) LIKE '%TOTAL ABASTO%' THEN 'TOTAL ABASTO'
        WHEN UPPER(nombre) LIKE '%TECKEL RUN%' THEN 'TECKEL RUN'
        WHEN UPPER(nombre) LIKE '%4PETS%' THEN '4PETS'
        WHEN UPPER(nombre) LIKE '%AEROPOSTALE%' THEN 'AEROPOSTALE'
        WHEN UPPER(nombre) LIKE '%ALICIA PLATE%' THEN 'ALICIA PLATE'
        WHEN UPPER(nombre) LIKE '%ALPHA SPORTS%' THEN 'ALPHA SPORTS'
        WHEN UPPER(nombre) LIKE '%AMERICAN LOOK%' THEN 'AMERICAN LOOK'
        WHEN UPPER(nombre) LIKE '%ANTEIKU MANGAS%' THEN 'ANTEIKU MANGAS'
        WHEN UPPER(nombre) LIKE '%BASIC%' THEN 'BASIC'
        WHEN UPPER(nombre) LIKE '%CARDON%' THEN 'CARDON'
        WHEN UPPER(nombre) LIKE '%CAT%' THEN 'CAT'
        WHEN UPPER(nombre) LIKE '%COLE HAAN%' THEN 'COLE HAAN'
        WHEN UPPER(nombre) LIKE '%CROCS%' THEN 'CROCS'
        WHEN UPPER(nombre) LIKE '%DANIEL CASSIN%' THEN 'DANIEL CASSIN'
        WHEN UPPER(nombre) LIKE '%DEJANDO HUELLAS%' THEN 'DEJANDO HUELLAS'
        WHEN UPPER(nombre) LIKE '%DIGI MARKETPLACE%' THEN 'DIGI MARKETPLACE'
        WHEN UPPER(nombre) LIKE '%DOSIS MAGISTRAL%' THEN 'DOSIS MAGISTRAL'
        WHEN UPPER(nombre) LIKE '%ELECTROBAN%' THEN 'ELECTROBAN'
        WHEN UPPER(nombre) LIKE '%ENRIQUE MATALON%' THEN 'ENRIQUE MATALON'
        WHEN UPPER(nombre) LIKE '%FARAON VAPES%' THEN 'FARAON VAPES'
        WHEN UPPER(nombre) LIKE '%FLORERIA FLORARTE%' THEN 'FLORERIA FLORARTE'
        WHEN UPPER(nombre) LIKE '%GH1S%' THEN 'GH1S'
        WHEN UPPER(nombre) LIKE '%GISELLE STEPHANIE%' THEN 'GISELLE STEPHANIE'
        WHEN UPPER(nombre) LIKE '%HARPER CLOTHING%' THEN 'HARPER CLOTHING'
        WHEN UPPER(nombre) LIKE '%IDEAS INDUMENTARIAS%' THEN 'IDEAS INDUMENTARIAS'
        WHEN UPPER(nombre) LIKE '%JOYERIA G & A%' THEN 'JOYERIA G & A'
        WHEN UPPER(nombre) LIKE '%JUGETERÍA ME ENCANTA%' THEN 'JUGETERÍA ME ENCANTA'
        WHEN UPPER(nombre) LIKE '%JUGUETERIA ME ENCANTA%' THEN 'JUGUETERIA ME ENCANTA'
        WHEN UPPER(nombre) LIKE '%KAPPA%' THEN 'KAPPA'
        WHEN UPPER(nombre) LIKE '%KEMSA%' THEN 'KEMSA'
        WHEN UPPER(nombre) LIKE '%LA HORA DE LAS COMPRAS%' THEN 'LA HORA DE LAS COMPRAS'
        WHEN UPPER(nombre) LIKE '%LALA KIDS%' THEN 'LALA KIDS'
        WHEN UPPER(nombre) LIKE '%LIBRURAS%' THEN 'LIBRURAS'
        WHEN UPPER(nombre) LIKE '%LOTTO%' THEN 'LOTTO'
        WHEN UPPER(nombre) LIKE '%MERREL%' THEN 'MERREL'
        WHEN UPPER(nombre) LIKE '%MUAR%' THEN 'MUAR'
        WHEN UPPER(nombre) LIKE '%MY SHUZZ%' THEN 'MY SHUZZ'
        WHEN UPPER(nombre) LIKE '%NAPOLES STORE%' THEN 'NAPOLES STORE'
        WHEN UPPER(nombre) LIKE '%NEW BALANCE%' THEN 'NEW BALANCE'
        WHEN UPPER(nombre) LIKE '%NIC.CYN & PRO FITWEAR%' THEN 'NIC.CYN & PRO FITWEAR'
        WHEN UPPER(nombre) LIKE '%NICE%' THEN 'NICE'
        WHEN UPPER(nombre) LIKE '%ÓPTICA VALEMAR%' THEN 'ÓPTICA VALEMAR'
        WHEN UPPER(nombre) LIKE '%PENINA%' THEN 'PENINA'
        WHEN UPPER(nombre) LIKE '%PUMA%' THEN 'PUMA'
        WHEN UPPER(nombre) LIKE '%PUNTO COMPRAS%' THEN 'PUNTO COMPRAS'
        WHEN UPPER(nombre) LIKE '%QUICK MARKET%' THEN 'QUICK MARKET'
        WHEN UPPER(nombre) LIKE '%SHOES 4 LESS%' THEN 'SHOES 4 LESS'
        WHEN UPPER(nombre) LIKE '%SKECHERS%' THEN 'SKECHERS'
        WHEN UPPER(nombre) LIKE '%TAFE SPORT%' THEN 'TAFE SPORT'
        WHEN UPPER(nombre) LIKE '%TERMIC%' THEN 'TERMIC'
        WHEN UPPER(nombre) LIKE '%TIENDA LAS FLORES%' THEN 'TIENDA LAS FLORES'
        WHEN UPPER(nombre) LIKE '%TIENDA YANKEE%' THEN 'TIENDA YANKEE'
        WHEN UPPER(nombre) LIKE '%TIMBERLAND%' THEN 'TIMBERLAND'
        WHEN UPPER(nombre) LIKE '%TISSE%' THEN 'TISSE'
        WHEN UPPER(nombre) LIKE '%VAPE MUNDO%' THEN 'VAPE MUNDO'
        WHEN UPPER(nombre) LIKE '%WAKA%' THEN 'WAKA'
        WHEN UPPER(nombre) LIKE '%WINKEL%' THEN 'WINKEL'
        WHEN UPPER(nombre) LIKE '%STAY PY%' THEN 'STAY PY'
        WHEN UPPER(nombre) LIKE '%LPT%' THEN 'LPT'
        WHEN UPPER(nombre) LIKE '%TOUT PETIT%' THEN 'TOUT PETIT'
        WHEN UPPER(nombre) LIKE '%CLUB CERRO PORTEÑO%' THEN 'CLUB CERRO PORTEÑO'
        WHEN UPPER(nombre) LIKE '%G5 EVENTOS 3%' THEN 'G5 EVENTOS 3'
        WHEN UPPER(nombre) LIKE '%TRANSCHACO PADEL%' THEN 'TRANSCHACO PADEL'
        WHEN UPPER(nombre) LIKE '%NOVA%' THEN 'NOVA'
        WHEN UPPER(nombre) LIKE '%NISSEI%' THEN 'NISSEI'
        WHEN UPPER(nombre) LIKE '%PILETAS Y JUGUETES%' THEN 'PILETAS Y JUGUETES'
        WHEN UPPER(nombre) LIKE '%ESTILO SPORT%' THEN 'ESTILO SPORT'
        WHEN UPPER(nombre) LIKE '%LA MANTIS%' THEN 'LA MANTIS'
        WHEN UPPER(nombre) LIKE '%ESTILO OUTLET%' THEN 'ESTILO OUTLET'
        WHEN UPPER(nombre) LIKE '%PIZZERÍA POPULAR%' THEN 'PIZZERÍA POPULAR'
        WHEN UPPER(nombre) LIKE '%DON PAPALO%' THEN 'DON PAPALO'
        WHEN UPPER(nombre) LIKE '%PLANAZO%' THEN 'PLANAZO'
        WHEN UPPER(nombre) LIKE '%FERIA DE ARTESANOS%' THEN 'FERIA DE ARTESANOS'
        WHEN UPPER(nombre) LIKE '%GRECIA BOUTIQUE%' THEN 'GRECIA BOUTIQUE'
        WHEN UPPER(nombre) LIKE '%MY LIFE NUTRITION%' THEN 'MY LIFE NUTRITION'
        WHEN UPPER(nombre) LIKE '%FIESTA HAWAIANA%' THEN 'FIESTA HAWAIANA'
        WHEN UPPER(nombre) LIKE '%UELA%' THEN 'UELA'
        WHEN UPPER(nombre) LIKE '%VICTOR NIELLA%' THEN 'VICTOR NIELLA'
        WHEN UPPER(nombre) LIKE '%COMERCIAL ARMIN CLAR%' THEN 'COMERCIAL ARMIN CLAR'
        WHEN UPPER(nombre) LIKE '%UPA%' THEN 'UPA'
        WHEN UPPER(nombre) LIKE '%DEPORT CENTER%' THEN 'DEPORT CENTER'
        WHEN UPPER(nombre) LIKE '%CLUB OLIMPIA%' THEN 'CLUB OLIMPIA'
        WHEN UPPER(nombre) LIKE '%FOOD PARK SB%' THEN 'FOOD PARK SB'
        WHEN UPPER(nombre) LIKE '%PIZZERIA POPULAR%' THEN 'PIZZERIA POPULAR'
        WHEN UPPER(nombre) LIKE '%PENINA SHOES%' THEN 'PENINA SHOES'
        WHEN UPPER(nombre) LIKE '%TOUT PETI%' THEN 'TOUT PETI'
        WHEN UPPER(nombre) LIKE '%BROOKSFIELD%' THEN 'BROOKSFIELD'
        WHEN UPPER(nombre) LIKE '%MIMA STORE%' THEN 'MIMA STORE'
        WHEN UPPER(nombre) LIKE '%COPA AIRLINES%' THEN 'COPA AIRLINES'
        WHEN UPPER(nombre) LIKE '%MEGASHOP%' THEN 'MEGASHOP'
        WHEN UPPER(nombre) LIKE '%SAONA SPA%' THEN 'SAONA SPA'
        WHEN UPPER(nombre) LIKE '%PAPAYA%' THEN 'PAPAYA'
        WHEN UPPER(nombre) LIKE '%PAPAYA MESA%' THEN 'PAPAYA MESA'
        WHEN UPPER(nombre) LIKE '%WYNWOOD%' THEN 'WYNWOOD'
        WHEN UPPER(nombre) LIKE '%MATCH%' THEN 'MATCH'
        WHEN UPPER(nombre) LIKE '%TECH HOUSE%' THEN 'TECH HOUSE'
        WHEN UPPER(nombre) LIKE '%MAQUICENTER%' THEN 'MAQUICENTER'
        WHEN UPPER(nombre) LIKE '%KFC%' THEN 'KFC'
        WHEN UPPER(nombre) LIKE '%NOVO RODEIO%' THEN 'NOVO RODEIO'
        WHEN UPPER(nombre) LIKE '%CARNAVAL ENCARNACENO%' THEN 'CARNAVAL ENCARNACENO'
        WHEN UPPER(nombre) LIKE '%MILORD HOTEL%' THEN 'MILORD HOTEL'
        WHEN UPPER(nombre) LIKE '%MILORD RESTAURANTE%' THEN 'MILORD RESTAURANTE'
        WHEN UPPER(nombre) LIKE '%25 APART HOTEL%' THEN '25 APART HOTEL'
        WHEN UPPER(nombre) LIKE '%PORTOBELLO%' THEN 'PORTOBELLO'
        WHEN UPPER(nombre) LIKE '%AMERICAN SHOP%' THEN 'AMERICAN SHOP'
        WHEN UPPER(nombre) LIKE '%BISTRO%' THEN 'BISTRO'
        WHEN UPPER(nombre) LIKE '%LA FAMILIA%' THEN 'LA FAMILIA'
        WHEN UPPER(nombre) LIKE '%TIARI%' THEN 'TIARI'
        WHEN UPPER(nombre) LIKE '%MUNDO URBANO%' THEN 'MUNDO URBANO'
        WHEN UPPER(nombre) LIKE '%MAXIFARMA%' THEN 'MAXIFARMA'
        WHEN UPPER(nombre) LIKE '%CARMELITAS SPA%' THEN 'CARMELITAS SPA'
        WHEN UPPER(nombre) LIKE '%BODY TRAINING%' THEN 'BODY TRAINING'
        WHEN UPPER(nombre) LIKE '%SANTA CATALINA FERRETERIA%' THEN 'SANTA CATALINA FERRETERIA'
        WHEN UPPER(nombre) LIKE '%FUSION PIZZA Y TERRAZA%' THEN 'FUSION PIZZA Y TERRAZA'
        WHEN UPPER(nombre) LIKE '%FUSION ALTITUD ROOFTOP%' THEN 'FUSION ALTITUD ROOFTOP'
        WHEN UPPER(nombre) LIKE '%NARMA%' THEN 'NARMA'
        WHEN UPPER(nombre) LIKE '%CASA ANGELA%' THEN 'CASA ANGELA'
        WHEN UPPER(nombre) LIKE '%SPORT CENTER%' THEN 'SPORT CENTER'
        WHEN UPPER(nombre) LIKE '%IRON STORE%' THEN 'IRON STORE'
        WHEN UPPER(nombre) LIKE '%JAVI DEPORTES%' THEN 'JAVI DEPORTES'
        WHEN UPPER(nombre) LIKE '%CASA BIRI%' THEN 'CASA BIRI'
        WHEN UPPER(nombre) LIKE '%FITNESS%' THEN 'FITNESS'
        WHEN UPPER(nombre) LIKE '%SPORT SHOP%' THEN 'SPORT SHOP'
        WHEN UPPER(nombre) LIKE '%CASA SION%' THEN 'CASA SION'
        WHEN UPPER(nombre) LIKE '%DEPORTI%' THEN 'DEPORTI'
        WHEN UPPER(nombre) LIKE '%OLIMPIA STORE%' THEN 'OLIMPIA STORE'
        WHEN UPPER(nombre) LIKE '%ROOKIE%' THEN 'ROOKIE'
        WHEN UPPER(nombre) LIKE '%NIKE%' THEN 'NIKE'
        WHEN UPPER(nombre) LIKE '%META SPORTS%' THEN 'META SPORTS'
        WHEN UPPER(nombre) LIKE '%STOCK EXPRESS%' THEN 'STOCK EXPRESS'
        WHEN UPPER(nombre) LIKE '%S6%' THEN 'SUPERSEIS'
        WHEN UPPER(nombre) LIKE '%SALEMMA%' THEN 'SALEMMA'
    ELSE 'OTRO' END AS BRAND_APROX   

    from seller_final where ts_fecha_creacion>=date'2025-09-22'

