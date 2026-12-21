import GeistCameraShimCore
import Testing

@Suite
struct CameraDevicesTests {
    @Test
    func frontDevices_Duo_ListsVirtualThenPhysicalCameras() {
        #expect(geistcam_frontDevices("iPhone19,4", true).map(\.intValue) == [26, 27, 23, 22])
    }

    @Test
    func frontDevices_UnsupportedRuntimeOrModel_PreservesSingleWideCamera() {
        #expect(geistcam_frontDevices("iPhone19,4", false).map(\.intValue) == [2])
        #expect(geistcam_frontDevices("iPhone19,3", true).map(\.intValue) == [2])
        #expect(geistcam_frontDevices(nil, true).map(\.intValue) == [2])
    }

    @Test
    func constituentType_DisplayChanges_TracksOnlyBuiltInScreens() {
        let outer = geistcam_constituentType("primary", .audio)
        let inner = geistcam_constituentType("primary-1", outer)
        #expect(outer == .outer)
        #expect(inner == .inner)
        #expect(geistcam_constituentType("external-0", inner) == inner)
        #expect(geistcam_constituentType(nil, outer) == outer)
        #expect(geistcam_constituentType("primary", inner) == outer)
    }
}
