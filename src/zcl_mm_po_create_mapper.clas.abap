*&---------------------------------------------------------------------*
*& Class ZCL_MM_PO_CREATE_MAPPER
*&---------------------------------------------------------------------*
*& Domain request -> BAPI payload. Two normalisations live here
*& and nowhere else:
*&
*& 1. Item numbering. Callers send items as a plain list; SAP
*&    numbers PO items 10, 20, 30... so later insertions have
*&    room. The mapper assigns those numbers; the caller never
*&    invents them (and never collides with them).
*& 2. Code normalisation. Organizational codes and material
*&    numbers are upper-case, space-trimmed keys in SAP. Doing
*&    it once, here, keeps validator and gateway honest about
*&    what will actually be sent.
*&
*& Pure function: same request in, same payload out. That is
*& what makes the mapping reviewable in a test instead of only
*& observable inside a live system.
*&---------------------------------------------------------------------*
CLASS zcl_mm_po_create_mapper DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    METHODS map
      IMPORTING
        is_request       TYPE zcl_mm_po_create_validator=>ty_request
      RETURNING
        VALUE(rs_payload) TYPE zif_mm_po_bapi_gateway=>ty_payload.

  PRIVATE SECTION.
    METHODS code
      IMPORTING
        iv_value       TYPE string
      RETURNING
        VALUE(rv_code) TYPE string.

ENDCLASS.


CLASS zcl_mm_po_create_mapper IMPLEMENTATION.

  METHOD map.
    rs_payload-header = VALUE #(
      doc_type  = code( is_request-doc_type )
      vendor    = code( is_request-vendor )
      purch_org = code( is_request-purch_org )
      pur_group = code( is_request-pur_group )
      comp_code = code( is_request-comp_code )
      currency  = code( is_request-currency )
      doc_date  = is_request-doc_date ).

    LOOP AT is_request-items INTO DATA(ls_item).
      APPEND VALUE #(
        item_no       = sy-tabix * 10
        material      = code( ls_item-material )
        plant         = code( ls_item-plant )
        quantity      = ls_item-quantity
        unit          = code( ls_item-unit )
        net_price     = ls_item-net_price
        price_unit    = ls_item-price_unit
        delivery_date = ls_item-delivery_date )
        TO rs_payload-items.
    ENDLOOP.
  ENDMETHOD.

  METHOD code.
    rv_code = to_upper( condense( iv_value ) ).
  ENDMETHOD.

ENDCLASS.
