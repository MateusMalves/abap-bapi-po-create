*&---------------------------------------------------------------------*
*& ABAP Unit tests for ZCL_MM_PO_CREATE_VALIDATOR and
*& ZCL_MM_PO_CREATE_MAPPER.
*& Not executed in this environment (no SAP system) - see README.
*&---------------------------------------------------------------------*
CLASS ltcl_validator DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS valid_request_passes FOR TESTING.
    METHODS missing_vendor_rejected FOR TESTING.
    METHODS empty_items_rejected FOR TESTING.
    METHODS zero_quantity_rejected FOR TESTING.
    METHODS zero_price_rejected FOR TESTING.
    METHODS delivery_before_doc_rejected FOR TESTING.
    METHODS all_errors_reported_at_once FOR TESTING.
    METHODS mapper_numbers_items_by_ten FOR TESTING.
    METHODS mapper_normalises_codes FOR TESTING.

    METHODS valid_request
      RETURNING
        VALUE(rs_request)
          TYPE zcl_mm_po_create_validator=>ty_request.
ENDCLASS.


CLASS ltcl_validator IMPLEMENTATION.

  METHOD valid_request.
    rs_request = VALUE #(
      doc_type = 'NB' vendor = 'FORN01' purch_org = '1000'
      pur_group = '001' comp_code = '1000' currency = 'BRL'
      doc_date = '20261228'
      items = VALUE #(
        ( material = 'MAT-100' plant = '1000' quantity = 10
          unit = 'UN' net_price = '10.50' price_unit = 1
          delivery_date = '20270115' ) ) ).
  ENDMETHOD.

  METHOD valid_request_passes.
    DATA(lt) = NEW zcl_mm_po_create_validator( )->validate(
      valid_request( ) ).
    cl_abap_unit_assert=>assert_initial( lt ).
  ENDMETHOD.

  METHOD missing_vendor_rejected.
    DATA(ls_req) = valid_request( ).
    CLEAR ls_req-vendor.
    DATA(lt) = NEW zcl_mm_po_create_validator( )->validate(
      ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = lt[ 1 ]-field exp = 'VENDOR' ).
  ENDMETHOD.

  METHOD empty_items_rejected.
    DATA(ls_req) = valid_request( ).
    CLEAR ls_req-items.
    DATA(lt) = NEW zcl_mm_po_create_validator( )->validate(
      ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = lt[ 1 ]-code exp = 'EMPTY' ).
  ENDMETHOD.

  METHOD zero_quantity_rejected.
    DATA(ls_req) = valid_request( ).
    ls_req-items[ 1 ]-quantity = 0.
    DATA(lt) = NEW zcl_mm_po_create_validator( )->validate(
      ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = lt[ 1 ]-code exp = 'NOT_POSITIVE' ).
  ENDMETHOD.

  METHOD zero_price_rejected.
    DATA(ls_req) = valid_request( ).
    ls_req-items[ 1 ]-net_price = 0.
    DATA(lt) = NEW zcl_mm_po_create_validator( )->validate(
      ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = lt[ 1 ]-field exp = 'ITEMS[1]-NET_PRICE' ).
  ENDMETHOD.

  METHOD delivery_before_doc_rejected.
    DATA(ls_req) = valid_request( ).
    ls_req-items[ 1 ]-delivery_date = '20261201'.
    DATA(lt) = NEW zcl_mm_po_create_validator( )->validate(
      ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = lt[ 1 ]-code exp = 'BEFORE_DOC_DATE' ).
  ENDMETHOD.

  METHOD all_errors_reported_at_once.
    DATA(ls_req) = valid_request( ).
    CLEAR ls_req-vendor.
    CLEAR ls_req-currency.
    ls_req-items[ 1 ]-quantity = 0.
    DATA(lt) = NEW zcl_mm_po_create_validator( )->validate(
      ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( lt ) exp = 3 ).
  ENDMETHOD.

  METHOD mapper_numbers_items_by_ten.
    DATA(ls_req) = valid_request( ).
    APPEND ls_req-items[ 1 ] TO ls_req-items.
    DATA(ls_payload) =
      NEW zcl_mm_po_create_mapper( )->map( ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_payload-items[ 1 ]-item_no exp = 10 ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_payload-items[ 2 ]-item_no exp = 20 ).
  ENDMETHOD.

  METHOD mapper_normalises_codes.
    DATA(ls_req) = valid_request( ).
    ls_req-vendor = ' forn01 '.
    ls_req-items[ 1 ]-material = 'mat-100'.
    DATA(ls_payload) =
      NEW zcl_mm_po_create_mapper( )->map( ls_req ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_payload-header-vendor exp = 'FORN01' ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_payload-items[ 1 ]-material exp = 'MAT-100' ).
  ENDMETHOD.

ENDCLASS.
