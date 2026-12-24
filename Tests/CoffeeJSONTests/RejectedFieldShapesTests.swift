import Testing
import Foundation
@testable import CoffeeJSON

/// A modeled member with the wrong JSON type is ignored, not repaired.
///
/// The format repairs one shape by name, a number in a grind's `setting`. A
/// string where a list belongs is not that shape, so it reads as absent, and
/// the document is read.
@Suite("Field shapes the format does not repair")
struct RejectedFieldShapesTests {
    @Test("a bean's process written as a bare string reads as absent")
    func beanProcessAsString() throws {
        let bean = try #require(try decodeWireDocument(
            #"{"coffeejson":"1.0","beans":[{"name":"Nano Challa","process":"washed"}]}"#).beans?.first)
        #expect(bean.name == "Nano Challa")
        #expect(bean.process == nil)
    }

    @Test("an origin item's process written as a bare string reads as absent")
    func originItemProcessAsString() throws {
        let item = try #require(try decodeWireDocument(
            #"{"coffeejson":"1.0","beans":[{"name":"Blend","origin":{"items":[{"country":"ET","process":"natural"}]}}]}"#
        ).beans?.first?.origin?.items?.first)
        #expect(item.country == "ET")
        #expect(item.process == nil)
    }

    @Test("through the codec the bean imports with no process")
    func throughTheCodec() throws {
        let document = try Codec.decodeDocument(
            Data(#"{"coffeejson":"1.0","beans":[{"name":"N","process":"washed"}]}"#.utf8))
        #expect(document.beans.first?.name == "N")
        #expect(document.beans.first?.process == [])
    }

    // A singular `producer` is an unknown key: ignored on decode like any
    // other, so the document still imports, and credits nobody, because the
    // schema's shape credited nobody. Silently dropping a name is the
    // forward-compatibility contract working as specified, not a fallback.
    @Test("a singular producer key is ignored, and the document still imports")
    func singularProducerIsUnknown() throws {
        let item = try #require(try decodeWireDocument(
            #"{"coffeejson":"1.0","beans":[{"name":"Nano Challa","origin":{"items":[{"country":"ET","producer":"Ato Ayana"}]}}]}"#
        ).beans?.first?.origin?.items?.first)
        #expect(item.producers == nil)
        #expect(item.country == "ET")
    }

    @Test("the shapes the schema does define still decode")
    func currentShapes() throws {
        let bean = try #require(try decodeWireDocument(#"""
        {"coffeejson":"1.0","beans":[{"name":"Nano Challa","process":["anaerobic","honey"],
          "origin":{"items":[{"country":"ET","process":["natural"],
            "producers":[{"name":"Ato Ayana","role":"producer"}]}]}}]}
        """#).beans?.first)
        #expect(bean.process == ["anaerobic", "honey"])
        let item = try #require(bean.origin?.items?.first)
        #expect(item.process == ["natural"])
        #expect(item.producers?.map(\.name) == ["Ato Ayana"])
    }

    @Test("a process that is neither a string nor a list reads as absent too")
    func processWrongTypeEntirely() throws {
        let bean = try #require(try decodeWireDocument(
            #"{"coffeejson":"1.0","beans":[{"name":"Nano Challa","process":42}]}"#).beans?.first)
        #expect(bean.process == nil)
    }
}
