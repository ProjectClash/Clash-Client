import SwiftUI

 
 
 
 
 
 
 
 
 
 
@MainActor
public final class ClashHostedSave: ObservableObject {
     
    @Published public var canSave = false
     
    @Published public var isSaving = false
     
    public var save: () -> Void = {}
     
     
    public var cancel: (() -> Void)?
     
     
     
     
     
     
    public var leave: () -> Void = {}

    public init() {}
}
