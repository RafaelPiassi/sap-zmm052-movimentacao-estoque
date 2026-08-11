*&---------------------------------------------------------------------*
*& Report  ZMMR052
*& Movimentacao de Materiais (MB51) com Estoque Atual e Estoque W (MB58)
*& Transacao: ZMM052
*& Desenvolvedor: RPIASSI - Rafael Piassi
*&---------------------------------------------------------------------*
*& Objetivo:
*&   Lista UMA linha por movimento de material (estilo MB51) no periodo
*&   informado (data a data), mostrando o tipo de movimento, quantidade,
*&   e a origem -> destino (centro / local de negocio / deposito).
*&   Para cada material traz, como colunas, o ESTOQUE ATUAL (livre, MARD)
*&   e o ESTOQUE EM TERCEIROS especial W no cliente (MSKU / MB58).
*&
*& Tabelas SAP utilizadas:
*&   MKPF  - Cabecalho do documento de material (BUDAT = data lancamento)
*&   MSEG  - Itens do documento de material (base MB51)
*&   MARA  - Material (grupo de material MATKL)
*&   MARD  - Estoque por deposito (LABST = estoque atual livre)  [MB52]
*&   MSKU  - Estoque especial no cliente, tipo W (KULAB)         [MB58]
*&   T001W - Centros (J_1BBRANCH = local de negocio do centro)
*&   T001K - Area de avaliacao (vincula centro/BWKEY a empresa BUKRS)
*&   T001  - Empresas (BUTXT)
*&   J_1BBRANCH - Locais de negocio / filiais (NAME = descritivo)
*&   T156T - Textos do tipo de movimento (LTEXT)
*&   MAKT  - Textos de material (MAKTX)
*&   T023T - Textos de grupo de material (WGBEZ)
*&   KNA1  - Clientes (NAME1)
*&   LFA1  - Fornecedores (NAME1)
*&
*& Premissas a confirmar no ambiente:
*&   - Local de negocio derivado de T001W-J_1BBRANCH (centro emissor ->
*&     centro recebedor UMWRK). Ajustar caso a determinacao seja outra.
*&   - Texto do tipo de movimento lido de T156T-LTEXT.
*&---------------------------------------------------------------------*
REPORT zmmr052
  NO STANDARD PAGE HEADING
  LINE-SIZE 255.

TABLES: mkpf, mseg, mara, t001, j_1bbranch.

"======================================================================
" Tipos locais
"======================================================================
TYPES:
  " Linha de saida (uma por movimento)
  BEGIN OF ty_out,
    budat        TYPE budat,        "Data do movimento
    mblnr        TYPE mblnr,        "Doc. material
    mjahr        TYPE mjahr,        "Ano do doc.
    zeile        TYPE mblpo,        "Item do doc.
    bwart        TYPE bwart,        "Tipo de movimento
    bwart_txt    TYPE char30,       "Descr. do tipo de movimento
    es           TYPE char1,        "E = Entrada / S = Saida
    matnr        TYPE matnr,        "Material
    maktx        TYPE maktx,        "Descr. do material
    matkl        TYPE matkl,        "Grupo de material
    wgbez        TYPE wgbez,        "Descr. do grupo de material
    menge        TYPE menge_d,      "Quantidade
    meins        TYPE meins,        "Unidade de medida
    bukrs        TYPE bukrs,        "Empresa
    butxt        TYPE butxt,        "Nome da empresa
    " Origem
    werks_de     TYPE werks_d,      "Centro origem
    werks_de_txt TYPE t001w-name1,  "Descr. centro origem
    bupla_de     TYPE j_1bbranch-branch, "Local negocio origem
    bupla_de_txt TYPE j_1bbranch-name,    "Descr. local negocio origem
    lgort_de     TYPE lgort_d,      "Deposito origem
    " Destino
    werks_para     TYPE werks_d,    "Centro destino
    werks_para_txt TYPE t001w-name1, "Descr. centro destino
    bukrs_para     TYPE bukrs,      "Empresa do centro destino (interno)
    bupla_para     TYPE j_1bbranch-branch, "Local negocio destino
    bupla_para_txt TYPE j_1bbranch-name,   "Descr. local negocio destino
    lgort_para     TYPE lgort_d,    "Deposito destino
    " Parceiros
    kunnr        TYPE kunnr,        "Cliente
    name_cli     TYPE kna1-name1,   "Nome do cliente
    lifnr        TYPE lifnr,        "Fornecedor
    name_forn    TYPE lfa1-name1,   "Nome do fornecedor
    charg        TYPE charg_d,      "Lote
    dmbtr        TYPE dmbtr,        "Valor do movimento
    " Estoques (snapshot atual)
    estoq_atual  TYPE labst,        "Estoque atual livre (MARD)
    estoq_qual   TYPE labst,        "Estoque em controle qualidade
    estoq_bloq   TYPE labst,        "Estoque bloqueado
    estoq_terc   TYPE kulab,        "Estoque em terceiros W (MSKU/MB58)
  END OF ty_out,

  " Bruto lido de MKPF/MSEG/MARA
  BEGIN OF ty_raw,
    mblnr TYPE mblnr,
    mjahr TYPE mjahr,
    zeile TYPE mblpo,
    budat TYPE budat,
    bwart TYPE bwart,
    shkzg TYPE shkzg,
    matnr TYPE matnr,
    matkl TYPE matkl,
    werks TYPE werks_d,
    lgort TYPE lgort_d,
    charg TYPE charg_d,
    menge TYPE menge_d,
    meins TYPE meins,
    kunnr TYPE kunnr,
    lifnr TYPE lifnr,
    umwrk TYPE werks_d,
    umlgo TYPE lgort_d,
    dmbtr TYPE dmbtr,
  END OF ty_raw,

  " Centro -> empresa / local de negocio
  BEGIN OF ty_plant,
    werks  TYPE werks_d,
    name1  TYPE t001w-name1,
    branch TYPE t001w-j_1bbranch,
    bukrs  TYPE bukrs,
  END OF ty_plant,

  " Estoque atual por material/centro/deposito (MARD)
  BEGIN OF ty_mard,
    matnr TYPE matnr,
    werks TYPE werks_d,
    lgort TYPE lgort_d,
    labst TYPE labst,
    insme TYPE insme,
    speme TYPE speme,
  END OF ty_mard,

  " Estoque W no cliente por material/centro (MSKU)
  BEGIN OF ty_terc,
    matnr TYPE matnr,
    werks TYPE werks_d,
    kulab TYPE kulab,
  END OF ty_terc.

"======================================================================
" Dados globais
"======================================================================
DATA:
  gt_out   TYPE TABLE OF ty_out,
  gs_out   TYPE ty_out,
  gt_raw   TYPE TABLE OF ty_raw,
  gt_plant TYPE HASHED TABLE OF ty_plant WITH UNIQUE KEY werks,
  gr_werks TYPE RANGE OF werks_d.

"======================================================================
" Tela de selecao
"======================================================================
SELECTION-SCREEN BEGIN OF BLOCK b_opt WITH FRAME TITLE tit_opt.
  PARAMETERS p_vari   TYPE disvariant-variant.
  PARAMETERS p_maxrec TYPE i DEFAULT 999999.
SELECTION-SCREEN END OF BLOCK b_opt.

SELECTION-SCREEN BEGIN OF BLOCK b_sel WITH FRAME TITLE tit_sel.
  SELECT-OPTIONS s_budat FOR mkpf-budat OBLIGATORY.
  SELECT-OPTIONS s_bukrs FOR t001-bukrs.
  SELECT-OPTIONS s_bupla FOR j_1bbranch-branch.
  SELECT-OPTIONS s_werks FOR mseg-werks.
  SELECT-OPTIONS s_lgort FOR mseg-lgort.
  SELECT-OPTIONS s_matnr FOR mseg-matnr MATCHCODE OBJECT mat1.
  SELECT-OPTIONS s_charg FOR mseg-charg.
  SELECT-OPTIONS s_matkl FOR mara-matkl.
  SELECT-OPTIONS s_kunnr FOR mseg-kunnr.
  SELECT-OPTIONS s_lifnr FOR mseg-lifnr.
  SELECT-OPTIONS s_bwart FOR mseg-bwart.
SELECTION-SCREEN END OF BLOCK b_sel.

SELECTION-SCREEN BEGIN OF BLOCK b_est WITH FRAME TITLE tit_est.
  PARAMETERS p_soterc AS CHECKBOX DEFAULT space.
SELECTION-SCREEN END OF BLOCK b_est.

"======================================================================
" Inicializacao de textos
"======================================================================
INITIALIZATION.
  tit_opt = 'Opcoes de Exibicao'.
  tit_sel = 'Parametros de Selecao'.
  tit_est = 'Estoque em Terceiros'.

"======================================================================
" Value help (F4) - Variante de layout ALV
"======================================================================
AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_vari.
  DATA ls_vari_fh TYPE disvariant.
  ls_vari_fh-report = sy-repid.
  CALL FUNCTION 'REUSE_ALV_VARIANT_F4'
    EXPORTING
      is_variant = ls_vari_fh
      i_save     = 'A'
    IMPORTING
      es_variant = ls_vari_fh
    EXCEPTIONS
      not_found  = 1
      OTHERS     = 2.
  IF sy-subrc = 0.
    p_vari = ls_vari_fh-variant.
  ENDIF.

"======================================================================
" Value help (F4) - Pesquisa de lote (por material, com validade)
"======================================================================
AT SELECTION-SCREEN ON VALUE-REQUEST FOR s_charg-low.
  PERFORM f_f4_lote CHANGING s_charg-low.
AT SELECTION-SCREEN ON VALUE-REQUEST FOR s_charg-high.
  PERFORM f_f4_lote CHANGING s_charg-high.

"======================================================================
" Processamento principal
"======================================================================
START-OF-SELECTION.
  PERFORM f_carregar_centros.
  PERFORM f_selecionar_movimentos.

  IF gt_out IS INITIAL.
    MESSAGE 'Nenhum movimento encontrado para os filtros informados.' TYPE 'S'
            DISPLAY LIKE 'W'.
    STOP.
  ENDIF.

  PERFORM f_enriquecer_dados.
  PERFORM f_carregar_estoques.
  PERFORM f_filtrar_terceiros.
  PERFORM f_exibir_alv.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_f4_lote
*& Pesquisa de lote (F4): lotes do(s) material(is) informado(s),
*& a partir do mestre de lotes MCH1, exibindo material/lote/validade.
*&--------------------------------------------------------------------*
FORM f_f4_lote CHANGING cv_charg TYPE charg_d.

  TYPES: BEGIN OF ty_f4_lote,
           matnr TYPE matnr,
           charg TYPE charg_d,
           vfdat TYPE vfdat,
         END OF ty_f4_lote.

  DATA: lt_val TYPE TABLE OF ty_f4_lote,
        lt_ret TYPE TABLE OF ddshretval,
        ls_ret TYPE ddshretval.

  " Lote e definido por material (MCH1). Respeita o filtro de material,
  " se informado na tela.
  SELECT matnr charg vfdat
    FROM mch1
    INTO CORRESPONDING FIELDS OF TABLE lt_val
    UP TO 500 ROWS
   WHERE matnr IN s_matnr
     AND charg IN s_charg.

  SORT lt_val BY matnr charg.
  DELETE ADJACENT DUPLICATES FROM lt_val COMPARING matnr charg.

  IF lt_val IS INITIAL.
    MESSAGE 'Nenhum lote encontrado para os materiais informados.' TYPE 'S'
            DISPLAY LIKE 'W'.
    RETURN.
  ENDIF.

  CALL FUNCTION 'F4IF_INT_TABLE_VALUE_REQUEST'
    EXPORTING
      retfield        = 'CHARG'
      value_org       = 'S'
      window_title    = 'Pesquisa de Lote'
    TABLES
      value_tab       = lt_val
      return_tab      = lt_ret
    EXCEPTIONS
      parameter_error = 1
      no_values_found = 2
      OTHERS          = 3.

  IF sy-subrc = 0.
    READ TABLE lt_ret INTO ls_ret INDEX 1.
    IF sy-subrc = 0.
      cv_charg = ls_ret-fieldval.
    ENDIF.
  ENDIF.

ENDFORM.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_carregar_centros
*& Carrega T001W (centro -> empresa / local de negocio) e monta a
*& restricao de centros a partir dos filtros empresa/local/centro.
*&--------------------------------------------------------------------*
FORM f_carregar_centros.

  DATA: lt_w   TYPE TABLE OF ty_plant,
        ls_w   TYPE ty_plant,
        ls_rng LIKE LINE OF gr_werks.

  " Todos os centros com empresa (T001K) e local de negocio (T001W).
  " INTO TABLE posicional: a ordem dos campos segue ty_plant
  " (werks, name1, branch, bukrs).
  SELECT w~werks w~name1 w~j_1bbranch k~bukrs
    FROM t001w AS w
    INNER JOIN t001k AS k ON k~bwkey = w~bwkey
    INTO TABLE lt_w.

  LOOP AT lt_w INTO ls_w.
    INSERT ls_w INTO TABLE gt_plant.
  ENDLOOP.

  " Restricao de centros conforme empresa / local de negocio / centro
  IF s_bukrs IS NOT INITIAL OR s_bupla IS NOT INITIAL OR s_werks IS NOT INITIAL.

    LOOP AT lt_w INTO ls_w.
      CHECK ls_w-bukrs  IN s_bukrs
        AND ls_w-branch IN s_bupla
        AND ls_w-werks  IN s_werks.
      ls_rng-sign   = 'I'.
      ls_rng-option = 'EQ'.
      ls_rng-low    = ls_w-werks.
      APPEND ls_rng TO gr_werks.
    ENDLOOP.

    IF gr_werks IS INITIAL.
      MESSAGE 'Nenhum centro corresponde aos filtros de empresa/local de negocio/centro.'
              TYPE 'S' DISPLAY LIKE 'W'.
      STOP.
    ENDIF.

  ENDIF.

ENDFORM.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_selecionar_movimentos
*& Le os movimentos (MKPF + MSEG + MARA) e monta a saida basica.
*&--------------------------------------------------------------------*
FORM f_selecionar_movimentos.

  DATA: ls_raw   TYPE ty_raw,
        ls_plant TYPE ty_plant,
        lv_wdest TYPE werks_d.

  SELECT h~mblnr h~mjahr s~zeile h~budat
         s~bwart s~shkzg s~matnr m~matkl s~werks s~lgort s~charg
         s~menge s~meins s~kunnr s~lifnr s~umwrk s~umlgo s~dmbtr
    INTO CORRESPONDING FIELDS OF TABLE gt_raw
    FROM mkpf AS h
    INNER JOIN mseg AS s ON s~mblnr = h~mblnr
                        AND s~mjahr = h~mjahr
    INNER JOIN mara AS m ON m~matnr = s~matnr
    UP TO p_maxrec ROWS
   WHERE h~budat IN s_budat
     AND s~werks IN gr_werks
     AND s~lgort IN s_lgort
     AND s~matnr IN s_matnr
     AND s~charg IN s_charg
     AND m~matkl IN s_matkl
     AND s~kunnr IN s_kunnr
     AND s~lifnr IN s_lifnr
     AND s~bwart IN s_bwart.

  LOOP AT gt_raw INTO ls_raw.
    CLEAR gs_out.

    gs_out-budat = ls_raw-budat.
    gs_out-mblnr = ls_raw-mblnr.
    gs_out-mjahr = ls_raw-mjahr.
    gs_out-zeile = ls_raw-zeile.
    gs_out-bwart = ls_raw-bwart.
    gs_out-matnr = ls_raw-matnr.
    gs_out-matkl = ls_raw-matkl.
    gs_out-menge = ls_raw-menge.
    gs_out-meins = ls_raw-meins.
    gs_out-charg = ls_raw-charg.
    gs_out-kunnr = ls_raw-kunnr.
    gs_out-lifnr = ls_raw-lifnr.
    gs_out-dmbtr = ls_raw-dmbtr.

    " Sentido do movimento
    IF ls_raw-shkzg = 'S'.
      gs_out-es = 'E'.            "Entrada (debito de estoque)
    ELSE.
      gs_out-es = 'S'.            "Saida (credito de estoque)
    ENDIF.

    " Origem
    gs_out-werks_de = ls_raw-werks.
    gs_out-lgort_de = ls_raw-lgort.

    " Destino (transferencias). Se nao houver centro recebedor mas houver
    " deposito recebedor, trata-se de transferencia dentro do mesmo centro.
    lv_wdest = ls_raw-umwrk.
    IF lv_wdest IS INITIAL AND ls_raw-umlgo IS NOT INITIAL.
      lv_wdest = ls_raw-werks.
    ENDIF.
    gs_out-werks_para = lv_wdest.
    gs_out-lgort_para = ls_raw-umlgo.

    " Empresa e local de negocio (origem)
    READ TABLE gt_plant INTO ls_plant WITH TABLE KEY werks = ls_raw-werks.
    IF sy-subrc = 0.
      gs_out-bukrs        = ls_plant-bukrs.
      gs_out-werks_de_txt = ls_plant-name1.
      gs_out-bupla_de     = ls_plant-branch.
    ENDIF.

    " Local de negocio (destino)
    IF lv_wdest IS NOT INITIAL.
      READ TABLE gt_plant INTO ls_plant WITH TABLE KEY werks = lv_wdest.
      IF sy-subrc = 0.
        gs_out-werks_para_txt = ls_plant-name1.
        gs_out-bukrs_para     = ls_plant-bukrs.
        gs_out-bupla_para     = ls_plant-branch.
      ENDIF.
    ENDIF.

    APPEND gs_out TO gt_out.
  ENDLOOP.

ENDFORM.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_enriquecer_dados
*& Adiciona descritivos: empresa, local de negocio, material, grupo
*& de material, tipo de movimento, cliente e fornecedor.
*&--------------------------------------------------------------------*
FORM f_enriquecer_dados.

  TYPES: BEGIN OF ty_branch_key,
           bukrs  TYPE bukrs,
           branch TYPE j_1bbranch-branch,
         END OF ty_branch_key.

  DATA: lt_t001  TYPE TABLE OF t001,
        lt_makt  TYPE TABLE OF makt,
        lt_t023t TYPE TABLE OF t023t,
        lt_t156t TYPE TABLE OF t156t,
        lt_kna1  TYPE TABLE OF kna1,
        lt_lfa1  TYPE TABLE OF lfa1,
        lt_brn   TYPE TABLE OF j_1bbranch,
        lt_bkey  TYPE TABLE OF ty_branch_key,
        ls_bkey  TYPE ty_branch_key.

  DATA: ls_t001  TYPE t001,
        ls_makt  TYPE makt,
        ls_t023t TYPE t023t,
        ls_t156t TYPE t156t,
        ls_kna1  TYPE kna1,
        ls_lfa1  TYPE lfa1,
        ls_brn   TYPE j_1bbranch.

  " --- Coleta de chaves distintas ---
  DATA: lt_matnr TYPE TABLE OF matnr,
        lt_matkl TYPE TABLE OF matkl,
        lt_bwart TYPE TABLE OF bwart,
        lt_kunnr TYPE TABLE OF kunnr,
        lt_lifnr TYPE TABLE OF lifnr,
        lt_bukrs TYPE TABLE OF bukrs.

  LOOP AT gt_out INTO gs_out.
    APPEND gs_out-matnr TO lt_matnr.
    APPEND gs_out-matkl TO lt_matkl.
    APPEND gs_out-bwart TO lt_bwart.
    APPEND gs_out-bukrs TO lt_bukrs.
    IF gs_out-kunnr IS NOT INITIAL.
      APPEND gs_out-kunnr TO lt_kunnr.
    ENDIF.
    IF gs_out-lifnr IS NOT INITIAL.
      APPEND gs_out-lifnr TO lt_lifnr.
    ENDIF.
    " Chaves de local de negocio (origem e destino)
    IF gs_out-bupla_de IS NOT INITIAL.
      ls_bkey-bukrs = gs_out-bukrs. ls_bkey-branch = gs_out-bupla_de.
      APPEND ls_bkey TO lt_bkey.
    ENDIF.
    IF gs_out-bupla_para IS NOT INITIAL.
      ls_bkey-bukrs = gs_out-bukrs_para. ls_bkey-branch = gs_out-bupla_para.
      APPEND ls_bkey TO lt_bkey.
    ENDIF.
  ENDLOOP.

  SORT lt_matnr. DELETE ADJACENT DUPLICATES FROM lt_matnr.
  SORT lt_matkl. DELETE ADJACENT DUPLICATES FROM lt_matkl.
  SORT lt_bwart. DELETE ADJACENT DUPLICATES FROM lt_bwart.
  SORT lt_bukrs. DELETE ADJACENT DUPLICATES FROM lt_bukrs.
  SORT lt_kunnr. DELETE ADJACENT DUPLICATES FROM lt_kunnr.
  SORT lt_lifnr. DELETE ADJACENT DUPLICATES FROM lt_lifnr.
  SORT lt_bkey BY bukrs branch. DELETE ADJACENT DUPLICATES FROM lt_bkey COMPARING bukrs branch.

  " --- Empresa (T001) ---
  IF lt_bukrs IS NOT INITIAL.
    SELECT * FROM t001 INTO TABLE lt_t001
      FOR ALL ENTRIES IN lt_bukrs
      WHERE bukrs = lt_bukrs-table_line.
    SORT lt_t001 BY bukrs.
  ENDIF.

  " --- Local de negocio (J_1BBRANCH) ---
  IF lt_bkey IS NOT INITIAL.
    SELECT * FROM j_1bbranch INTO TABLE lt_brn
      FOR ALL ENTRIES IN lt_bkey
      WHERE bukrs  = lt_bkey-bukrs
        AND branch = lt_bkey-branch.
    SORT lt_brn BY bukrs branch.
  ENDIF.

  " --- Material (MAKT) ---
  IF lt_matnr IS NOT INITIAL.
    SELECT matnr maktx FROM makt INTO CORRESPONDING FIELDS OF TABLE lt_makt
      FOR ALL ENTRIES IN lt_matnr
      WHERE matnr = lt_matnr-table_line
        AND spras = sy-langu.
    SORT lt_makt BY matnr.
  ENDIF.

  " --- Grupo de material (T023T) ---
  IF lt_matkl IS NOT INITIAL.
    SELECT matkl wgbez FROM t023t INTO CORRESPONDING FIELDS OF TABLE lt_t023t
      FOR ALL ENTRIES IN lt_matkl
      WHERE matkl = lt_matkl-table_line
        AND spras = sy-langu.
    SORT lt_t023t BY matkl.
  ENDIF.

  " --- Tipo de movimento (T156T) ---
  IF lt_bwart IS NOT INITIAL.
    SELECT * FROM t156t INTO TABLE lt_t156t
      FOR ALL ENTRIES IN lt_bwart
      WHERE spras = sy-langu
        AND bwart = lt_bwart-table_line.
    SORT lt_t156t BY bwart.
  ENDIF.

  " --- Cliente (KNA1) ---
  IF lt_kunnr IS NOT INITIAL.
    SELECT kunnr name1 FROM kna1 INTO CORRESPONDING FIELDS OF TABLE lt_kna1
      FOR ALL ENTRIES IN lt_kunnr
      WHERE kunnr = lt_kunnr-table_line.
    SORT lt_kna1 BY kunnr.
  ENDIF.

  " --- Fornecedor (LFA1) ---
  IF lt_lifnr IS NOT INITIAL.
    SELECT lifnr name1 FROM lfa1 INTO CORRESPONDING FIELDS OF TABLE lt_lfa1
      FOR ALL ENTRIES IN lt_lifnr
      WHERE lifnr = lt_lifnr-table_line.
    SORT lt_lfa1 BY lifnr.
  ENDIF.

  " --- Aplica descritivos ---
  LOOP AT gt_out INTO gs_out.

    READ TABLE lt_t001 INTO ls_t001 WITH KEY bukrs = gs_out-bukrs BINARY SEARCH.
    IF sy-subrc = 0.
      gs_out-butxt = ls_t001-butxt.
    ENDIF.

    READ TABLE lt_makt INTO ls_makt WITH KEY matnr = gs_out-matnr BINARY SEARCH.
    IF sy-subrc = 0.
      gs_out-maktx = ls_makt-maktx.
    ENDIF.

    READ TABLE lt_t023t INTO ls_t023t WITH KEY matkl = gs_out-matkl BINARY SEARCH.
    IF sy-subrc = 0.
      gs_out-wgbez = ls_t023t-wgbez.
    ENDIF.

    READ TABLE lt_t156t INTO ls_t156t WITH KEY bwart = gs_out-bwart BINARY SEARCH.
    IF sy-subrc = 0.
      gs_out-bwart_txt = ls_t156t-ltext.
    ENDIF.

    IF gs_out-kunnr IS NOT INITIAL.
      READ TABLE lt_kna1 INTO ls_kna1 WITH KEY kunnr = gs_out-kunnr BINARY SEARCH.
      IF sy-subrc = 0.
        gs_out-name_cli = ls_kna1-name1.
      ENDIF.
    ENDIF.

    IF gs_out-lifnr IS NOT INITIAL.
      READ TABLE lt_lfa1 INTO ls_lfa1 WITH KEY lifnr = gs_out-lifnr BINARY SEARCH.
      IF sy-subrc = 0.
        gs_out-name_forn = ls_lfa1-name1.
      ENDIF.
    ENDIF.

    IF gs_out-bupla_de IS NOT INITIAL.
      READ TABLE lt_brn INTO ls_brn
        WITH KEY bukrs = gs_out-bukrs branch = gs_out-bupla_de BINARY SEARCH.
      IF sy-subrc = 0.
        gs_out-bupla_de_txt = ls_brn-name.
      ENDIF.
    ENDIF.

    IF gs_out-bupla_para IS NOT INITIAL.
      READ TABLE lt_brn INTO ls_brn
        WITH KEY bukrs = gs_out-bukrs_para branch = gs_out-bupla_para BINARY SEARCH.
      IF sy-subrc = 0.
        gs_out-bupla_para_txt = ls_brn-name.
      ENDIF.
    ENDIF.

    MODIFY gt_out FROM gs_out.
  ENDLOOP.

ENDFORM.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_carregar_estoques
*& Estoque atual (MARD) por material/centro/deposito e estoque em
*& terceiros W no cliente (MSKU) por material/centro.
*&--------------------------------------------------------------------*
FORM f_carregar_estoques.

  TYPES: BEGIN OF ty_mw_key,
           matnr TYPE matnr,
           werks TYPE werks_d,
         END OF ty_mw_key.

  DATA: lt_mard  TYPE TABLE OF ty_mard,
        ls_mard  TYPE ty_mard,
        lt_msku  TYPE TABLE OF ty_terc,   "agregado matnr+werks
        ls_msku  TYPE ty_terc,
        lt_mwkey TYPE TABLE OF ty_mw_key,
        ls_mwkey TYPE ty_mw_key,
        lt_msrc  TYPE TABLE OF ty_terc.   "bruto MSKU

  " Chaves distintas material+centro
  LOOP AT gt_out INTO gs_out.
    ls_mwkey-matnr = gs_out-matnr.
    ls_mwkey-werks = gs_out-werks_de.
    APPEND ls_mwkey TO lt_mwkey.
  ENDLOOP.
  SORT lt_mwkey BY matnr werks.
  DELETE ADJACENT DUPLICATES FROM lt_mwkey COMPARING matnr werks.

  CHECK lt_mwkey IS NOT INITIAL.

  " --- Estoque atual (MARD) ---
  SELECT matnr werks lgort labst insme speme
    FROM mard INTO CORRESPONDING FIELDS OF TABLE lt_mard
    FOR ALL ENTRIES IN lt_mwkey
    WHERE matnr = lt_mwkey-matnr
      AND werks = lt_mwkey-werks.
  SORT lt_mard BY matnr werks lgort.

  " --- Estoque em terceiros W no cliente (MSKU / MB58) ---
  SELECT matnr werks kulab
    FROM msku INTO CORRESPONDING FIELDS OF TABLE lt_msrc
    FOR ALL ENTRIES IN lt_mwkey
    WHERE matnr = lt_mwkey-matnr
      AND werks = lt_mwkey-werks
      AND sobkz = 'W'.

  " Agrega por material+centro
  LOOP AT lt_msrc INTO ls_msku.
    COLLECT ls_msku INTO lt_msku.
  ENDLOOP.
  SORT lt_msku BY matnr werks.

  " --- Aplica nas linhas ---
  LOOP AT gt_out INTO gs_out.

    " Estoque atual no deposito de origem do movimento
    READ TABLE lt_mard INTO ls_mard
      WITH KEY matnr = gs_out-matnr
               werks = gs_out-werks_de
               lgort = gs_out-lgort_de BINARY SEARCH.
    IF sy-subrc = 0.
      gs_out-estoq_atual = ls_mard-labst.
      gs_out-estoq_qual  = ls_mard-insme.
      gs_out-estoq_bloq  = ls_mard-speme.
    ENDIF.

    " Estoque em terceiros W (por material/centro)
    READ TABLE lt_msku INTO ls_msku
      WITH KEY matnr = gs_out-matnr
               werks = gs_out-werks_de BINARY SEARCH.
    IF sy-subrc = 0.
      gs_out-estoq_terc = ls_msku-kulab.
    ENDIF.

    MODIFY gt_out FROM gs_out.
  ENDLOOP.

ENDFORM.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_filtrar_terceiros
*& Filtro opcional: somente itens com estoque em terceiros W > 0.
*&--------------------------------------------------------------------*
FORM f_filtrar_terceiros.

  CHECK p_soterc = abap_true.

  DELETE gt_out WHERE estoq_terc <= 0.

  IF gt_out IS INITIAL.
    MESSAGE 'Nenhum item com estoque em terceiros (W) para os filtros informados.'
            TYPE 'S' DISPLAY LIKE 'W'.
    STOP.
  ENDIF.

ENDFORM.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_exibir_alv  - grid ALV (cl_salv_table)
*&--------------------------------------------------------------------*
FORM f_exibir_alv.

  DATA:
    lo_alv    TYPE REF TO cl_salv_table,
    lo_cols   TYPE REF TO cl_salv_columns_table,
    lo_funcs  TYPE REF TO cl_salv_functions_list,
    lo_layout TYPE REF TO cl_salv_layout,
    ls_key    TYPE salv_s_layout_key,
    lo_sorts  TYPE REF TO cl_salv_sorts,
    lo_aggr   TYPE REF TO cl_salv_aggregations,
    lx_msg    TYPE REF TO cx_salv_msg.

  TRY.
      cl_salv_table=>factory(
        IMPORTING r_salv_table = lo_alv
        CHANGING  t_table      = gt_out
      ).

      lo_funcs = lo_alv->get_functions( ).
      lo_funcs->set_all( abap_true ).

      lo_layout = lo_alv->get_layout( ).
      ls_key-report = sy-repid.
      lo_layout->set_key( ls_key ).
      lo_layout->set_save_restriction( if_salv_c_layout=>restrict_none ).
      IF p_vari IS NOT INITIAL.
        lo_layout->set_initial_layout( p_vari ).
      ENDIF.

      lo_cols = lo_alv->get_columns( ).
      lo_cols->set_optimize( abap_true ).

      " --- Movimento ---
      PERFORM f_set_coluna USING lo_cols 'BUDAT'     'Data do Movimento'    'Data Mov.'      'Dat' 10  abap_true.
      PERFORM f_set_coluna USING lo_cols 'MBLNR'     'Documento de Material' 'Doc. Material' 'Doc' 12  abap_true.
      PERFORM f_set_coluna USING lo_cols 'MJAHR'     'Ano do Documento'     'Ano Doc.'       'Ano'  6  abap_false.
      PERFORM f_set_coluna USING lo_cols 'ZEILE'     'Item do Documento'    'Item'           'It'   6  abap_false.
      PERFORM f_set_coluna USING lo_cols 'BWART'     'Tipo de Movimento'    'Tp. Mov.'       'TMv'  6  abap_true.
      PERFORM f_set_coluna USING lo_cols 'BWART_TXT' 'Descricao do Movimento' 'Descr. Mov.'  'DMv' 22  abap_true.
      PERFORM f_set_coluna USING lo_cols 'ES'        'Entrada/Saida'        'E/S'            'ES'   3  abap_true.
      " --- Material ---
      PERFORM f_set_coluna USING lo_cols 'MATNR'     'Codigo do Material'   'Cod. Material'  'Mat' 18  abap_true.
      PERFORM f_set_coluna USING lo_cols 'MAKTX'     'Descricao do Material' 'Descr. Mat.'   'DMa' 30  abap_true.
      PERFORM f_set_coluna USING lo_cols 'MATKL'     'Grupo de Materiais'   'Grupo Mat.'     'GMa' 12  abap_true.
      PERFORM f_set_coluna USING lo_cols 'WGBEZ'     'Descricao Grupo Mat.' 'Descr. Grupo'   'DGM' 25  abap_true.
      PERFORM f_set_coluna USING lo_cols 'MENGE'     'Quantidade'           'Quantidade'     'Qtd' 16  abap_true.
      PERFORM f_set_coluna USING lo_cols 'MEINS'     'Unidade'              'UM'             'UM'   5  abap_true.
      PERFORM f_set_coluna USING lo_cols 'CHARG'     'Lote'                 'Lote'           'Lot' 12  abap_true.
      " --- Empresa ---
      PERFORM f_set_coluna USING lo_cols 'BUKRS'     'Empresa'              'Empresa'        'Emp'  6  abap_true.
      PERFORM f_set_coluna USING lo_cols 'BUTXT'     'Nome da Empresa'      'Nome Empresa'   'NEm' 30  abap_true.
      " --- Origem ---
      PERFORM f_set_coluna USING lo_cols 'WERKS_DE'     'Centro Origem'        'Centro Orig.' 'CtO' 8  abap_true.
      PERFORM f_set_coluna USING lo_cols 'WERKS_DE_TXT' 'Descr. Centro Origem' 'Dsc.Ct.Orig.' 'DCO' 25 abap_false.
      PERFORM f_set_coluna USING lo_cols 'BUPLA_DE'     'Local Negocio Origem' 'Loc.Neg.Orig.' 'LNO' 8 abap_true.
      PERFORM f_set_coluna USING lo_cols 'BUPLA_DE_TXT' 'Descr. Local Neg. Origem' 'Dsc.LN Orig.' 'DLO' 25 abap_true.
      PERFORM f_set_coluna USING lo_cols 'LGORT_DE'     'Deposito Origem'      'Dep. Orig.'   'DpO' 8  abap_true.
      " --- Destino ---
      PERFORM f_set_coluna USING lo_cols 'WERKS_PARA'     'Centro Destino'        'Centro Dest.' 'CtD' 8  abap_true.
      PERFORM f_set_coluna USING lo_cols 'WERKS_PARA_TXT' 'Descr. Centro Destino' 'Dsc.Ct.Dest.' 'DCD' 25 abap_false.
      PERFORM f_set_coluna USING lo_cols 'BUKRS_PARA'     'Empresa Destino'       'Empr. Dest.'  'EmD'  6 abap_false.
      PERFORM f_set_coluna USING lo_cols 'BUPLA_PARA'     'Local Negocio Destino' 'Loc.Neg.Dest.' 'LND' 8 abap_true.
      PERFORM f_set_coluna USING lo_cols 'BUPLA_PARA_TXT' 'Descr. Local Neg. Destino' 'Dsc.LN Dest.' 'DLD' 25 abap_true.
      PERFORM f_set_coluna USING lo_cols 'LGORT_PARA'     'Deposito Destino'      'Dep. Dest.'   'DpD' 8  abap_true.
      " --- Parceiros ---
      PERFORM f_set_coluna USING lo_cols 'KUNNR'     'Cliente'              'Cliente'        'Cli' 10  abap_true.
      PERFORM f_set_coluna USING lo_cols 'NAME_CLI'  'Nome do Cliente'      'Nome Cliente'   'NCl' 30  abap_true.
      PERFORM f_set_coluna USING lo_cols 'LIFNR'     'Fornecedor'           'Fornecedor'     'For' 10  abap_true.
      PERFORM f_set_coluna USING lo_cols 'NAME_FORN' 'Nome do Fornecedor'   'Nome Fornec.'   'NFo' 30  abap_true.
      " --- Estoques ---
      PERFORM f_set_coluna USING lo_cols 'ESTOQ_ATUAL' 'Estoque Atual (Livre)' 'Est. Atual'   'EAt' 16 abap_true.
      PERFORM f_set_coluna USING lo_cols 'ESTOQ_TERC'  'Estoque em Terceiros (W)' 'Est. Terc.' 'ETe' 16 abap_true.
      PERFORM f_set_coluna USING lo_cols 'ESTOQ_QUAL'  'Estoque em Qualidade' 'Est. Qual.'   'EQu' 16 abap_false.
      PERFORM f_set_coluna USING lo_cols 'ESTOQ_BLOQ'  'Estoque Bloqueado'    'Est. Bloq.'   'EBl' 16 abap_false.
      PERFORM f_set_coluna USING lo_cols 'DMBTR'     'Valor do Movimento'   'Valor'          'Vlr' 16  abap_false.

      lo_sorts = lo_alv->get_sorts( ).
      lo_sorts->add_sort( columnname = 'BUDAT' ).
      lo_sorts->add_sort( columnname = 'MATNR' ).

      lo_aggr = lo_alv->get_aggregations( ).
      TRY.
          lo_aggr->add_aggregation(
            columnname  = 'MENGE'
            aggregation = if_salv_c_aggregation=>total ).
        CATCH cx_salv_not_found cx_salv_existing cx_salv_data_error. "#EC NO_HANDLER
      ENDTRY.

      lo_alv->display( ).

    CATCH cx_salv_msg INTO lx_msg.
      MESSAGE lx_msg->get_text( ) TYPE 'E'.
  ENDTRY.

ENDFORM.

"======================================================================
*&--------------------------------------------------------------------*
*& FORM f_set_coluna  - configura textos e largura de coluna ALV
*&--------------------------------------------------------------------*
FORM f_set_coluna
  USING io_cols    TYPE REF TO cl_salv_columns_table
        iv_name    TYPE lvc_fname
        iv_long    TYPE string
        iv_medium  TYPE string
        iv_short   TYPE string
        iv_len     TYPE lvc_outlen
        iv_visible TYPE abap_bool.

  DATA: lo_col   TYPE REF TO cl_salv_column_table,
        lv_long  TYPE scrtext_l,
        lv_med   TYPE scrtext_m,
        lv_short TYPE scrtext_s.

  TRY.
      lo_col ?= io_cols->get_column( iv_name ).
      lv_long  = iv_long.
      lv_med   = iv_medium.
      lv_short = iv_short.
      lo_col->set_long_text(   lv_long  ).
      lo_col->set_medium_text( lv_med   ).
      lo_col->set_short_text(  lv_short ).
      lo_col->set_output_length( iv_len ).
      lo_col->set_visible( iv_visible ).
    CATCH cx_salv_not_found.                           "#EC NO_HANDLER
  ENDTRY.

ENDFORM.
